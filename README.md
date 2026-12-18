# MNIST CNN 가속기 · Verilog와 Artix-7

Nexys4 DDR의 Artix-7 FPGA에서 28×28 손글씨 이미지를 분류합니다. 100 MHz에서 합성곱과 완전연결 계층을 병렬화해 이미지당 연산을 893,780사이클에서 67,477사이클로 줄였습니다. **연산 속도는 약 13.25배** 빨라졌지만, UART 전송을 포함한 왕복 시간은 여전히 80 ms를 넘습니다.

[측정 원본 CSV](results/mnist_board_accuracy_100_conv1k9_conv2out16_fc10_profile.csv) · [연산 코어](rtl/mnist_cnn_core.v) · [검증 기록](results/test_results.md) · [보드 연결](docs/board_bringup.md)

## 1. 연산 시간과 분류 정확도

| 검증 질문 | 결과 | 해석 |
| --- | ---: | --- |
| 한 장의 계산에 걸린 시간은 얼마인가? | 0.675 ms | 67,477사이클 ÷ 100 MHz |
| PC가 이미지를 보내고 응답을 받기까지는? | 평균 80.353 ms | UART 전송과 호스트 대기를 포함한 보드 측정 |
| FPGA와 Python이 같은 숫자를 예측했는가? | **100/100** | 고정소수점 구현의 일치 여부 |
| 예측한 숫자가 실제 정답인가? | **89/100** | UART로 전송한 보드 표본의 정확도 |
| 전체 MNIST 테스트 세트에서는? | 8,273/10,000 | Python 기준 모델의 정확도 |

모델과 보드가 같은 오답을 낸 11건도 구현 일치율에 포함됩니다. 표본 수가 다르므로 보드 정확도와 전체 테스트 정확도를 직접 비교하면 안 됩니다.

<details>
<summary>정확도 그래프와 보드 혼동 행렬</summary>

![평가 집합별 정확도](docs/figures/accuracy_results.png)

![보드 예측 혼동 행렬](docs/figures/board_confusion_matrix.png)

</details>

## 2. 입력에서 예측까지

UART로 받은 이미지 한 장을 BRAM에 저장합니다. 체크섬이 맞으면 추론을 시작하고, 두 번의 합성곱과 풀링을 거친 뒤 10개 클래스 중 점수가 가장 높은 숫자를 UART와 7세그먼트 표시기로 내보냅니다.

![CNN 가속기 데이터 경로](docs/figures/architecture.png)

| 단계 | 병렬화 단위 | 사이클 | 전체 연산 중 비중 |
| --- | --- | ---: | ---: |
| [Conv1](rtl/conv1_kernel9_mac.v) | 3×3 커널의 9개 탭 | 53,312 | 79.0% |
| [Conv2](rtl/conv2_channel8_mac.v) | 입력 8채널과 출력 16채널 | 11,809 | 17.5% |
| [FC](rtl/fc_systolic10_mac.v) | 클래스 10개의 점수를 동시 누산 | 2,356 | 3.5% |

세 계층의 합은 보드 카운터의 `0x00010795`와 일치합니다. 연산만 개선하려면 Conv1을, 사용자가 기다리는 시간을 줄이려면 통신 경로를 먼저 살펴볼 수 있습니다.

<details>
<summary>고정소수점 형식과 재양자화</summary>

| 신호 | 형식 |
| --- | --- |
| Input image | `uint8`, 0..255 |
| Conv / FC weights | `int8` |
| Bias | `int32` |
| Accumulator | `int32` |
| Conv activation | `ReLU(acc >>> SHIFT)`, `uint8` saturation |
| FC output | `int32` logits |
| Output | argmax digit, 0..9 |

| Layer | Shift |
| --- | ---: |
| Conv1 requant | 7 |
| Conv2 requant | 9 |

</details>

<details>
<summary>UART 패킷과 실제 응답 형식</summary>

입력 packet:

```text
0x55 0xAA
784 payload bytes
checksum = sum(payload) & 0xff
```

출력 packet:

```text
digit,0x<total cycles>,C1=0x<conv1 cycles>,C2=0x<conv2 cycles>,FC=0x<fc cycles>\r\n
```

실제 보드 응답 예시:

```text
b'7,0x00010795,C1=0x0000D040,C2=0x00002E21,FC=0x00000934\r\n'
```

8-digit 7-segment display는 최신 결과를 latch해서 `7.010795`처럼 표시합니다. 앞의 `7`은 예측 digit이고, 뒤의 `010795`는 cycle counter 하위 6자리 hex입니다.

</details>

## 3. 병렬화 비용

초기 설계에서 최종 설계까지 DSP 사용량은 2개에서 179개로, BRAM 사용량은 4.5타일에서 53.5타일로 증가했습니다. 최종 설계의 100 MHz 타이밍 여유(WNS)는 0.385 ns였습니다.

<details>
<summary>설계 변경 10단계별 사이클과 자원 사용량</summary>

| 구성 | RTL cycles | 100 MHz latency | DSP48E1 | BRAM tile | WNS |
| --- | ---: | ---: | ---: | ---: | ---: |
| Serial FC | 893,780 | 8.938 ms | 2 | 4.5 | 0.254 ns |
| FC systolic4 | 877,308 | 8.773 ms | 6 | 6.5 | 0.394 ns |
| Conv2x8 + FC4 | 369,276 | 3.693 ms | 16 | 11.5 | 0.668 ns |
| Conv2out2 + FC4 | 281,076 | 2.811 ms | 26 | 13.5 | 0.526 ns |
| Conv1K3 + Conv2out2 | 168,180 | 1.682 ms | 27 | 15.0 | 1.345 ns |
| Conv1K3 + Conv2out4 | 124,080 | 1.241 ms | 47 | 19.0 | 0.593 ns |
| Conv1K3 + Conv2out8 | 102,030 | 1.020 ms | 87 | 27.0 | 0.480 ns |
| Conv1K3 + Conv2out8 + FC10 | 97,318 | 0.973 ms | 93 | 33.0 | 0.494 ns |
| Conv1K3 + Conv2out16 + FC10 | 86,293 | 0.863 ms | 173 | 49.0 | 0.377 ns |
| Conv1K9 + Conv2out16 + FC10 | 67,477 | 0.675 ms | 179 | 53.5 | 0.385 ns |

</details>

<details>
<summary>합성·배치배선 결과와 타이밍</summary>

![Resource Utilization](docs/figures/resource_utilization.png)

Target: `xc7a100tcsg324-1`, 100 MHz constraint.

| Resource | Used | Available | Utilization |
| --- | ---: | ---: | ---: |
| Slice LUTs | 3,452 | 63,400 | 5.44% |
| Slice Registers | 2,172 | 126,800 | 1.71% |
| Block RAM Tile | 53.5 | 135 | 39.63% |
| DSP48E1 | 179 | 240 | 74.58% |

| Timing metric | Value |
| --- | ---: |
| WNS | 0.385 ns |
| TNS | 0.000 ns |
| WHS | 0.049 ns |
| THS | 0.000 ns |

DRC error는 0개입니다. DSP 관련 `DPIP-1`, `DPOP-1`, `DPOP-2`는 DSP input/output pipeline을 더 넣으면 성능/전력 측면에서 좋다는 권고 warning이며, 현재 100 MHz timing은 만족합니다.

</details>

## 4. 재현 절차

저장소 루트에서 Python과 Vivado 2024.2를 사용할 수 있는 PowerShell을 엽니다. 보드가 없을 때는 첫 단계까지 실행할 수 있습니다.

### 4.1 기준 모델과 RTL 비교

```powershell
python tools/verify_mem_model.py
vivado -mode batch -source vivado/run_xsim.tcl
vivado -mode batch -source vivado/run_uvm_lite.tcl
```

기준 모델의 예측 숫자, RTL의 출력, 전체 사이클 수를 순서대로 확인합니다. UART 검증에서는 잘못된 체크섬을 받은 뒤 정상 패킷을 다시 처리할 수 있는지도 검사합니다.

<details>
<summary>검증 항목과 통과 로그</summary>

![Verification Flow](docs/figures/verification_flow.png)

| 검증 항목 | Evidence |
| --- | --- |
| Python exact fixed-point model | `VERIFY_MEM_MODEL_PASS predicted=7` |
| CNN RTL simulation | `predicted_digit=7 expected=7 cycles=67477`, `TB_PASS` |
| Layer cycle counter | `layer_cycles conv1=53312 conv2=11809 fc=2356 sum=67477` |
| Result UART formatter | `RESULT_UART_TX_PASS text=7,0x00010795,C1=...` |
| UART image loader | `UART_LOADER_PASS good_writes=784 back_to_back=1 bad_writes=784` |
| 7-segment status | `SEVENSEG_STATUS_PASS result=7.010795 status=run/Err` |
| Button debounce | `BUTTON_DEBOUNCE_PASS pulses=2` |
| Top UART E2E | `TOP_UART_E2E_PASS response=7,0x00010795,C1=...` |
| Bad-checksum recovery | `TOP_UART_RECOVERY_PASS bad_checksum_blocked=1` |
| Manual start debounce | `TOP_MANUAL_START_PASS bounce_blocked=1` |
| Feature-map checksum | `FEATURE_DUMP_PASS p1_diff_count=0 p1_sum=56688` |
| UVM-lite UART verification | `UVM_LITE_PASS good_packets=5 bad_packets=1` |
| Vivado implementation | `IMPL_STATUS=write_bitstream Complete!` |
| Board programming | `PROGRAM_PASS build/mnist_cnn_top.bit` |
| Board smoke test | `BOARD_SMOKE_PASS repeat=3 expected=7` |
| Board MNIST evaluation | `MNIST_BOARD_EVAL total=100 correct=89 accuracy=0.8900` |

</details>

<details>
<summary>UART UVM-lite 테스트벤치 구성</summary>

UART image loader는 SystemVerilog class 기반 UVM-lite testbench를 포함합니다.

| Component | 역할 |
| --- | --- |
| `packet_item` | valid/bad checksum transaction |
| `loader_driver` | sync byte, payload, checksum drive |
| `loader_scoreboard` | write count, address order, payload, error pulse 검증 |
| sequence loop | good packet 5개 + bad checksum packet 1개 |

전체 UVM library 의존성 없이 Vivado XSim에서 바로 돌릴 수 있도록 작성했습니다.

</details>

### 4.2 비트스트림 생성과 보드 평가

USB/JTAG로 Nexys4 DDR을 연결하고 `COM4`를 실제 직렬 포트로 바꿉니다. 새 결과는 기존 측정 자료와 구분하도록 `board_local.csv`에 저장합니다.

```powershell
vivado -mode batch -source vivado/run_synth.tcl
vivado -mode batch -source vivado/program_bitstream.tcl
python -m pip install pyserial
python tools/evaluate_board_mnist.py COM4 --limit 100 --out results/board_local.csv
```

[평가 코드](tools/evaluate_board_mnist.py)의 CSV에서 `python_pred`와 `fpga_pred`를 비교하면 구현 차이를, `label`과 `fpga_pred`를 비교하면 분류 오류를 찾을 수 있습니다.

## 5. 검증 범위와 다음 실험

현재 모델은 고정 합성곱 특징 추출기와 학습한 int8 FC 가중치를 사용합니다. 분류 성능은 학습 가능한 계층을 늘린 뒤 같은 테스트 세트에서, 계산 지연은 Conv1 파이프라인 변경 전후의 사이클 수로 비교할 수 있습니다. 입력 인터페이스를 교체한 경우에는 왕복 시간도 별도로 측정해야 합니다.

[구현 이력](docs/implementation_log.md) · [확장 계획](docs/scaling_roadmap.md)

<details>
<summary>RTL·테스트벤치·도구 파일 목록</summary>

```text
rtl/mnist_cnn_core.v                  CNN accelerator core
rtl/conv1_kernel9_mac.v               Conv1 9-lane kernel MAC
rtl/conv2_channel8_mac.v              Conv2 8-channel MAC
rtl/fc_systolic10_mac.v               10-class FC systolic-style MAC
rtl/mnist_cnn_top.v                   Nexys4 DDR top
rtl/uart_image_loader.v               UART image packet loader
rtl/result_uart_tx.v                  UART result/profile transmitter
rtl/button_debounce.v                 Start button debounce one-shot
rtl/sevenseg_status.v                 8-digit result/status display

sim/tb_mnist_cnn_core.v               CNN RTL regression
sim/tb_mnist_cnn_top_uart.v           Top UART end-to-end regression
sim/tb_mnist_cnn_top_uart_recovery.v  Bad-checksum recovery regression
sim/tb_uart_image_loader_uvm_lite.sv  UVM-lite verification

tools/train_mnist_fc_export.py        MNIST int8 weight training/export
tools/verify_mem_model.py             Exact fixed-point reference checker
tools/evaluate_board_mnist.py         Board accuracy runner
tools/make_report_figures.py          README figure generator

vivado/run_xsim.tcl                   XSim regression
vivado/run_synth.tcl                  Implementation/bitstream flow
vivado/program_bitstream.tcl          Board programming
```

</details>
