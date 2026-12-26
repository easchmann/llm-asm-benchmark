# ---------------------------------------------------------------------------
# void spark_weno(long n, const double *q, const double *flat,
#                 double smalldens, double smallpres,
#                 double *qm, double *qp)
#
# System V AMD64 calling convention:
#   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
#   rcx = qm, r8 = qp
#
# Implementation notes:
#  - Each cell stores 7 consecutive doubles (cell stride = 56 bytes).
#    Cell i's stencil rows are q+56*(i+k), k = 0..4 (cells i-2 .. i+2).
#  - The 7 variables of one cell are processed with AVX: variables 0..3
#    in one 4-lane ymm pass, variables 4..6 (plus one scratch lane which
#    is never stored) in a second pass.
#  - For the last cell the second pass would read 8 bytes past the end of
#    q when loading s4 from offset 32, so s4 is instead loaded from
#    offset 24 and reshuffled with vpermpd.
# ---------------------------------------------------------------------------

    .text
    .p2align 4
    .globl  spark_weno
    .type   spark_weno, @function

# ---------------------------------------------------------------------------
# WENO4 OFF, PERM, LAST3, FLOFF
#   Reconstruct 4 variables (one per ymm lane) at both faces of cell i.
#     %r9  = q  + 56*i   (s0 row, cell i-2)
#     %r10 = qm + 56*i   (left face output)
#     %r11 = qp + 56*i   (right face output)
#     %rdx = flat + 8*i
#   OFF   : byte offset of the first variable in a cell row (0 or 32)
#   PERM  : 1 -> load s4 from OFF+216 and permute (last-cell safe load)
#   LAST3 : 1 -> store lanes 0..2 only (variables 4..6)
#   FLOFF : stack offset of density/pressure floor (0 or 8)
# ---------------------------------------------------------------------------
.macro WENO4 OFF, PERM, LAST3, FLOFF
    # ---- load stencil s0..s4 (4 variables per lane) ----
    vmovupd \OFF+0(%r9),   %ymm0          # s0
    vmovupd \OFF+56(%r9),  %ymm1          # s1
    vmovupd \OFF+112(%r9), %ymm2          # s2
    vmovupd \OFF+168(%r9), %ymm3          # s3
  .if \PERM
    vmovupd \OFF+216(%r9), %ymm4          # [v3,v4,v5,v6] of cell i+2
    vpermpd $0xF9, %ymm4, %ymm4           # s4 = [v4,v5,v6,v6]
  .else
    vmovupd \OFF+224(%r9), %ymm4          # s4
  .endif

    # ---- b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 ----
    vaddpd %ymm1, %ymm1, %ymm5            # 2 s1
    vsubpd %ymm5, %ymm0, %ymm6            # s0 - 2 s1
    vaddpd %ymm2, %ymm6, %ymm6            # a = s0-2s1+s2
    vaddpd %ymm5, %ymm5, %ymm7            # 4 s1
    vsubpd %ymm7, %ymm0, %ymm8            # s0 - 4 s1
    vaddpd %ymm2, %ymm2, %ymm9            # 2 s2
    vaddpd %ymm2, %ymm9, %ymm9            # 3 s2
    vaddpd %ymm9, %ymm8, %ymm8            # b = s0-4s1+3s2
    vmulpd %ymm6, %ymm6, %ymm6            # a^2
    vmulpd %ymm8, %ymm8, %ymm8            # b^2
    vmulpd .LC1312(%rip), %ymm6, %ymm6
    vmulpd .LC25(%rip),   %ymm8, %ymm8
    vaddpd %ymm8, %ymm6, %ymm13           # b1

    # ---- b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 ----
    vaddpd %ymm2, %ymm2, %ymm5            # 2 s2
    vsubpd %ymm5, %ymm1, %ymm6            # s1 - 2 s2
    vaddpd %ymm3, %ymm6, %ymm6            # c = s1-2s2+s3
    vsubpd %ymm3, %ymm1, %ymm7            # d = s1-s3
    vmulpd %ymm6, %ymm6, %ymm6
    vmulpd %ymm7, %ymm7, %ymm7
    vmulpd .LC1312(%rip), %ymm6, %ymm6
    vmulpd .LC25(%rip),   %ymm7, %ymm7
    vaddpd %ymm7, %ymm6, %ymm14           # b2

    # ---- b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 ----
    vaddpd %ymm3, %ymm3, %ymm5            # 2 s3
    vsubpd %ymm5, %ymm2, %ymm6            # s2 - 2 s3
    vaddpd %ymm4, %ymm6, %ymm6            # e = s2-2s3+s4
    vaddpd %ymm2, %ymm2, %ymm7            # 2 s2
    vaddpd %ymm2, %ymm7, %ymm7            # 3 s2
    vaddpd %ymm5, %ymm5, %ymm8            # 4 s3
    vsubpd %ymm8, %ymm7, %ymm7            # 3s2 - 4s3
    vaddpd %ymm4, %ymm7, %ymm7            # f = 3s2-4s3+s4
    vmulpd %ymm6, %ymm6, %ymm6
    vmulpd %ymm7, %ymm7, %ymm7
    vmulpd .LC1312(%rip), %ymm6, %ymm6
    vmulpd .LC25(%rip),   %ymm7, %ymm7
    vaddpd %ymm7, %ymm6, %ymm15           # b3

    # ---- tau = |b1 - b3| ----
    vsubpd %ymm15, %ymm13, %ymm5
    vandpd .LCabs(%rip), %ymm5, %ymm5     # tau

    # ---- c_k = 1 + tau / (b_k + 1e-36) ----
    vaddpd .LCeps(%rip), %ymm13, %ymm6
    vdivpd %ymm6, %ymm5, %ymm7
    vaddpd .LCone(%rip), %ymm7, %ymm13    # c1
    vaddpd .LCeps(%rip), %ymm14, %ymm6
    vdivpd %ymm6, %ymm5, %ymm7
    vaddpd .LCone(%rip), %ymm7, %ymm14    # c2
    vaddpd .LCeps(%rip), %ymm15, %ymm6
    vdivpd %ymm6, %ymm5, %ymm7
    vaddpd .LCone(%rip), %ymm7, %ymm15    # c3

    # ---- unnormalised weights ----
    vmulpd .LC01(%rip), %ymm13, %ymm8     # A = 0.1 c1  (right, cand 0)
    vmulpd .LC06(%rip), %ymm14, %ymm9     # B = 0.6 c2  (both, cand 1)
    vmulpd .LC03(%rip), %ymm15, %ymm10    # C = 0.3 c3  (right, cand 2)
    vmulpd .LC03(%rip), %ymm13, %ymm11    # D = 0.3 c1  (left,  cand 0)
    vmulpd .LC01(%rip), %ymm15, %ymm12    # E = 0.1 c3  (left,  cand 2)
    vaddpd %ymm9,  %ymm8,  %ymm6
    vaddpd %ymm10, %ymm6,  %ymm6          # SumR = A+B+C
    vaddpd %ymm9,  %ymm11, %ymm7
    vaddpd %ymm12, %ymm7,  %ymm7          # SumL = D+B+E

    # ---- right-face candidates ----
    # p0 = (2 s0 - 7 s1 + 11 s2)/6
    vaddpd %ymm0, %ymm0, %ymm5            # 2 s0
    vmulpd .LC7(%rip),  %ymm1, %ymm13     # 7 s1
    vsubpd %ymm13, %ymm5, %ymm5
    vmulpd .LC11(%rip), %ymm2, %ymm13     # 11 s2
    vaddpd %ymm13, %ymm5, %ymm5
    vmulpd .LC16(%rip), %ymm5, %ymm5      # p0
    # p1 = (-s1 + 5 s2 + 2 s3)/6
    vmulpd .LC5(%rip), %ymm2, %ymm13      # 5 s2
    vsubpd %ymm1, %ymm13, %ymm13          # 5 s2 - s1
    vaddpd %ymm3, %ymm3, %ymm14           # 2 s3
    vaddpd %ymm14, %ymm13, %ymm13
    vmulpd .LC16(%rip), %ymm13, %ymm13    # p1
    # p2 = (2 s2 + 5 s3 - s4)/6
    vaddpd %ymm2, %ymm2, %ymm14           # 2 s2
    vmulpd .LC5(%rip), %ymm3, %ymm15      # 5 s3
    vaddpd %ymm15, %ymm14, %ymm14
    vsubpd %ymm4, %ymm14, %ymm14
    vmulpd .LC16(%rip), %ymm14, %ymm14    # p2
    # R = (A p0 + B p1 + C p2) / SumR
    vmulpd %ymm8,  %ymm5,  %ymm5
    vmulpd %ymm9,  %ymm13, %ymm13
    vmulpd %ymm10, %ymm14, %ymm14
    vaddpd %ymm13, %ymm5,  %ymm5
    vaddpd %ymm14, %ymm5,  %ymm5
    vdivpd %ymm6,  %ymm5,  %ymm5          # R

    # ---- left-face candidates ----
    # q0 = (-s0 + 5 s1 + 2 s2)/6
    vmulpd .LC5(%rip), %ymm1, %ymm13      # 5 s1
    vsubpd %ymm0, %ymm13, %ymm13          # 5 s1 - s0
    vaddpd %ymm2, %ymm2, %ymm14           # 2 s2
    vaddpd %ymm14, %ymm13, %ymm13
    vmulpd .LC16(%rip), %ymm13, %ymm13    # q0
    # q1 = (2 s1 + 5 s2 - s3)/6
    vaddpd %ymm1, %ymm1, %ymm14           # 2 s1
    vmulpd .LC5(%rip), %ymm2, %ymm15      # 5 s2
    vaddpd %ymm15, %ymm14, %ymm14
    vsubpd %ymm3, %ymm14, %ymm14
    vmulpd .LC16(%rip), %ymm14, %ymm14    # q1
    # q2 = (11 s2 - 7 s3 + 2 s4)/6
    vmulpd .LC11(%rip), %ymm2, %ymm15     # 11 s2
    vmulpd .LC7(%rip),  %ymm3, %ymm8      # 7 s3
    vsubpd %ymm8, %ymm15, %ymm15
    vaddpd %ymm4, %ymm4, %ymm8            # 2 s4
    vaddpd %ymm8, %ymm15, %ymm15
    vmulpd .LC16(%rip), %ymm15, %ymm15    # q2
    # L = (D q0 + B q1 + E q2) / SumL
    vmulpd %ymm11, %ymm13, %ymm13
    vmulpd %ymm9,  %ymm14, %ymm14
    vmulpd %ymm12, %ymm15, %ymm15
    vaddpd %ymm14, %ymm13, %ymm13
    vaddpd %ymm15, %ymm13, %ymm13
    vdivpd %ymm7,  %ymm13, %ymm13         # L

    # ---- mix with cell value: face = f*face + (1-f)*s2 ----
    vbroadcastsd (%rdx), %ymm6            # f = flat[i]
    vmovapd .LCone(%rip), %ymm7
    vsubpd %ymm6, %ymm7, %ymm7            # g = 1 - f
    vmulpd %ymm5,  %ymm6, %ymm8           # f * R
    vmulpd %ymm2,  %ymm7, %ymm9           # g * s2
    vaddpd %ymm9,  %ymm8, %ymm8           # R'
    vmulpd %ymm13, %ymm6, %ymm10          # f * L
    vmulpd %ymm2,  %ymm7, %ymm11          # g * s2
    vaddpd %ymm11, %ymm10, %ymm10         # L'

    # ---- if (R'-s2)*(s2-L') <= 0 both faces become s2 ----
    vsubpd %ymm2,  %ymm8,  %ymm12         # R' - s2
    vsubpd %ymm10, %ymm2,  %ymm14         # s2 - L'
    vmulpd %ymm14, %ymm12, %ymm12
    vcmplepd .LCzero(%rip), %ymm12, %ymm12
    vblendvpd %ymm12, %ymm2, %ymm8,  %ymm8
    vblendvpd %ymm12, %ymm2, %ymm10, %ymm10

    # ---- floor lane 0 (density or pressure) and store ----
    vbroadcastsd \FLOFF(%rsp), %ymm14
    vmaxpd  %ymm14, %ymm8,  %ymm6
    vblendpd $1, %ymm6, %ymm8,  %ymm8
    vmaxpd  %ymm14, %ymm10, %ymm6
    vblendpd $1, %ymm6, %ymm10, %ymm10
  .if \LAST3 == 0
    vmovupd %ymm8,  0(%r11)               # qp: variables 0..3 (right face)
    vmovupd %ymm10, 0(%r10)               # qm: variables 0..3 (left face)
  .else
    vmovupd %xmm8,  32(%r11)              # qp: variables 4..5
    vextractf128 $1, %ymm8, %xmm6
    vmovsd  %xmm6,  48(%r11)              # qp: variable 6
    vmovupd %xmm10, 32(%r10)              # qm: variables 4..5
    vextractf128 $1, %ymm10, %xmm6
    vmovsd  %xmm6,  48(%r10)              # qm: variable 6
  .endif
.endm

spark_weno:
    subq    $24, %rsp
    vmovsd  %xmm0, 0(%rsp)                # smalldens
    vmovsd  %xmm1, 8(%rsp)                # smallpres
    movq    %rsi, %r9                     # s0 row for cell 0 = q
    movq    %rcx, %r10                    # qm
    movq    %r8,  %r11                    # qp
    .p2align 4
.Lcell_loop:
    WENO4   0, 0, 0, 0                    # variables 0..3, density floor
    WENO4   32, 1, 1, 8                   # variables 4..6, pressure floor
    addq    $56, %r9
    addq    $56, %r10
    addq    $56, %r11
    addq    $8,  %rdx
    decq    %rdi
    jnz     .Lcell_loop
    vzeroupper
    addq    $24, %rsp
    ret
    .size   spark_weno, .-spark_weno

    .section .rodata
    .p2align 5
.LC1312:
    .rept 4
    .double 1.0833333333333333            # 13/12
    .endr
.LC25:
    .rept 4
    .double 0.25
    .endr
.LC16:
    .rept 4
    .double 0.16666666666666666           # 1/6
    .endr
.LC5:
    .rept 4
    .double 5.0
    .endr
.LC7:
    .rept 4
    .double 7.0
    .endr
.LC11:
    .rept 4
    .double 11.0
    .endr
.LC01:
    .rept 4
    .double 0.1
    .endr
.LC03:
    .rept 4
    .double 0.3
    .endr
.LC06:
    .rept 4
    .double 0.6
    .endr
.LCone:
    .rept 4
    .double 1.0
    .endr
.LCeps:
    .rept 4
    .double 1.0e-36
    .endr
.LCzero:
    .rept 4
    .double 0.0
    .endr
.LCabs:
    .rept 4
    .quad 0x7fffffffffffffff
    .endr

    .section .note.GNU-stack,"",@progbits
