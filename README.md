# MNIST CNN 가속기 · Verilog와 Artix-7

Nexys4 DDR 보드가 UART로 받은 28×28 손글씨 이미지를 분류합니다. 합성곱과 완전연결 계층의 곱셈·누산을 병렬화하면서 **100 MHz 기준 연산 시간을 8.938 ms에서 0.675 ms로** 줄였습니다.

| 무엇을 검증했나 | 관찰 결과 |
| --- | --- |
| RTL이 고정소수점 모델과 같은 답을 내는가 | 보드와 Python의 예측이 100개 모두 일치 |
| 정답 숫자를 맞혔는가 | 보드 표본 100개 중 89개, Python 전체 평가 10,000개 중 8,273개 정답 |
| 전송을 포함하면 얼마나 걸리는가 | 연산 67,477사이클, UART 왕복 포함 평균 80.353 ms |

[보드 측정 CSV](results/mnist_board_accuracy_100_conv1k9_conv2out16_fc10_profile.csv) · [연산 코어](rtl/mnist_cnn_core.v) · [테스트 결과](results/test_results.md) · [보드 연결](docs/board_bringup.md)

처음 실행할 때는 [고정소수점 검증 코드](tools/verify_mem_model.py)부터 확인하세요. RTL 시뮬레이션, 합성, 보드 실험 순서는 [실행 방법](#실행-방법)에 있습니다.

## 결과 요약

| 항목 | 결과 |
| --- | ---: |
| 타깃 FPGA | `xc7a100tcsg324-1` |
| 클럭 | 100 MHz |
| 입력 | UART 또는 `.mem` 기반 28x28 MNIST 이미지 |
| 모델 | 고정 Conv/Pool feature extractor + 학습된 int8 FC head |
| Python 전체 MNIST test accuracy | 82.73% (`8273 / 10000`) |
| FPGA 보드 100샘플 accuracy | 89.00% (`89 / 100`) |
| FPGA vs Python fixed-point exact match | 100.00% (`100 / 100`) |
| RTL inference cycles | 67,477 cycles |
| RTL compute latency @100 MHz | 0.675 ms |
| UART 포함 보드 왕복 latency 평균 | 80.353 ms |
| Hardware cycle counter | `0x00010795` |
| Layer cycle profile | Conv1 53,312 / Conv2 11,809 / FC 2,356 |
| Timing | PASS, WNS 0.385 ns |
| Bitstream / DRC | PASS / DRC error 0 |

보드 테스트는 `COM4`에서 100개의 MNIST test image를 UART로 전송해 측정했습니다. FPGA 예측값은 Python fixed-point reference와 100개 모두 일치했고, MNIST label 기준으로는 89개를 맞췄습니다.

![Accuracy Results](docs/figures/accuracy_results.png)

## 아키텍처

![Architecture](docs/figures/architecture.png)

```text
UART / .mem image
  -> image BRAM
  -> Conv1 kernel9 MAC 3x3x1->8 + ReLU + 2x2 MaxPool
  -> Conv2 output16 x channel8 MAC 3x3x8->16 + ReLU + 2x2 MaxPool
  -> FC systolic10 7*7*16->10
  -> pipelined Argmax
  -> 7-segment display / UART result
```

RTL은 MNIST 테스트 이미지와 학습된 고정소수점 가중치를 사용합니다. 입력 이미지는 UART packet으로 로드할 수 있고, valid packet 수신 후 자동으로 CNN inference가 시작됩니다. 추론 결과는 UART와 8-digit 7-segment display로 출력됩니다.

## 병렬 MAC 구조

| 블록 | 구현 내용 |
| --- | --- |
| Conv1 | `conv1_kernel9_mac`: 3x3 kernel 9개 tap을 한 번에 처리 |
| Conv2 | `conv2_channel8_mac`: 8개 input channel 병렬 MAC |
| Conv2 output lane | 16개 output channel을 동시에 누산 |
| FC | `fc_systolic10_mac`: 10개 class logit 병렬 누산 |
| Argmax | pair/group 단계로 pipelined argmax 수행 |

성능 확장 이력:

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

## Fixed-Point 형식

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

## UART 프로토콜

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

## 검증 결과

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

## UVM-lite 검증

UART image loader는 SystemVerilog class 기반 UVM-lite testbench를 포함합니다.

| Component | 역할 |
| --- | --- |
| `packet_item` | valid/bad checksum transaction |
| `loader_driver` | sync byte, payload, checksum drive |
| `loader_scoreboard` | write count, address order, payload, error pulse 검증 |
| sequence loop | good packet 5개 + bad checksum packet 1개 |

전체 UVM library 의존성 없이 Vivado XSim에서 바로 돌릴 수 있도록 작성했습니다.

## Vivado 구현 결과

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

## 보드 평가

Vivado 2024.2 명령을 실행할 수 있는 PowerShell에서 저장소 루트를 기준으로 진행합니다. 먼저 아래 실행 방법에 따라 비트스트림을 생성한 뒤 USB/JTAG로 보드를 연결합니다. `COM4`는 연결된 보드의 직렬 포트로 바꾸세요.

```powershell
vivado -mode batch -source vivado\program_bitstream.tcl
```

100개 MNIST sample 평가:

```powershell
python tools\evaluate_board_mnist.py COM4 --limit 100 --out results\board_local.csv
```

최종 결과:

```text
MNIST_BOARD_EVAL total=100 correct=89 accuracy=0.8900 avg_latency_ms=80.353 out=results\mnist_board_accuracy_100_conv1k9_conv2out16_fc10_profile.csv
```

![Board Confusion Matrix](docs/figures/board_confusion_matrix.png)

## 실행 방법

Python reference 확인:

```powershell
python tools\verify_mem_model.py
```

Vivado XSim regression:

```powershell
vivado -mode batch -source vivado\run_xsim.tcl
```

UVM-lite verification:

```powershell
vivado -mode batch -source vivado\run_uvm_lite.tcl
```

Synthesis / implementation / bitstream:

```powershell
vivado -mode batch -source vivado\run_synth.tcl
```

## 주요 파일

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

## 한계와 다음 확장

- 고정된 특징 추출기와 학습한 FC 계층을 사용합니다. 전체 MNIST 테스트 정확도는 Python 모델 기준 82.73%입니다.
- UART 115200 baud 전송 시간이 board round-trip latency 대부분을 차지합니다. 실제 CNN compute는 0.675 ms 수준입니다.
- Conv2 FSM scheduling을 II=1 valid pipeline으로 바꾸거나 더 많은 tap lane을 넣으면 추가 성능 개선이 가능합니다.
- 카메라 입력, VGA/HDMI 출력, AXI-stream/AXI DMA를 붙이면 보드 입출력 경로를 확장할 수 있습니다.
