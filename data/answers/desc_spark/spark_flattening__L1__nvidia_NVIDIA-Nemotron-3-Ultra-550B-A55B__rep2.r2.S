.section .rodata
.align 16
const_1e_99: .double 1e-99
const_10:    .double 10.0
const_8_5:   .double 8.5
const_2:     .double 2.0
const_1_5:   .double 1.5
const_1_0:   .double 1.0
const_0_0:   .double 0.0
abs_mask:    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.macro INNER_LOOP base_reg
    # \base_reg (e.g. %r8) points to start of cell j (7 doubles)
    # Offsets from cell start (bytes):
    # density: 0, u: 8, v: 16, w: 24, pressure: 32, gamma: 40, ie: 48
    # Cell stride: 56 bytes.

    # d1 = |p[j+1] - p[j-1]|
    # p[j+1] at \base_reg + 56 + 32 = \base_reg + 88
    # p[j-1] at \base_reg - 56 + 32 = \base_reg - 24
    vmovsd  88(\base_reg), %xmm1          # p_jp1
    vmovsd  -24(\base_reg), %xmm2         # p_jm1
    vsubsd  %xmm2, %xmm1, %xmm1           # p_jp1 - p_jm1
    vandpd  abs_mask(%rip), %xmm1, %xmm1  # |p_jp1 - p_jm1|
    vmovsd  %xmm1, %xmm4                  # d1 in xmm4

    # d2 = |p[j+2] - p[j-2]|
    # p[j+2] at \base_reg + 112 + 32 = \base_reg + 144
    # p[j-2] at \base_reg - 112 + 32 = \base_reg - 80
    vmovsd  144(\base_reg), %xmm2         # p_jp2
    vmovsd  -80(\base_reg), %xmm3         # p_jm2
    vsubsd  %xmm3, %xmm2, %xmm2           # p_jp2 - p_jm2
    vandpd  abs_mask(%rip), %xmm2, %xmm2  # d2 in xmm2

    # beta = d1 / max(d2, 1e-99)
    vmaxsd  const_1e_99(%rip), %xmm2, %xmm2
    vdivsd  %xmm2, %xmm4, %xmm1           # beta = d1 / max(d2, 1e-99) in xmm1

    # z = d1 / (gamma[j] * p[j])
    # gamma at offset 40, p at offset 32
    vmovsd  40(\base_reg), %xmm2          # gamma_j
    vmovsd  32(\base_reg), %xmm3          # p_j
    vmulsd  %xmm3, %xmm2, %xmm2           # gamma_j * p_j
    vdivsd  %xmm2, %xmm4, %xmm4           # z = d1 / (gamma*p) in xmm4 (overwrite d1)

    # f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75) ))
    # (0.85 - beta) / 0.10 = 8.5 - 10*beta
    vmulsd  const_10(%rip), %xmm1, %xmm1  # 10*beta
    vmovsd  const_8_5(%rip), %xmm5        # 8.5
    vsubsd  %xmm1, %xmm5, %xmm5           # 8.5 - 10*beta
    vmaxsd  const_0_0(%rip), %xmm5, %xmm5 # max(0, ...)
    vminsd  const_1_0(%rip), %xmm5, %xmm5 # f = min(1, ...) in xmm5

    # f2 = min(1, (0.75 - z) / (0.75 - 0.25))
    # (0.75 - z) / 0.50 = 1.5 - 2*z
    vmulsd  const_2(%rip), %xmm4, %xmm2   # 2*z
    vmovsd  const_1_5(%rip), %xmm3        # 1.5
    vsubsd  %xmm2, %xmm3, %xmm3           # 1.5 - 2*z
    vminsd  const_1_0(%rip), %xmm3, %xmm3 # f2 = min(1, ...) in xmm3

    # f_cond = max(f, f2)
    vmaxsd  %xmm3, %xmm5, %xmm4           # f_cond in xmm4

    # condition: u[j+1] < u[j-1]
    # u (x-vel) offset 8
    # u[j+1] at \base_reg + 56 + 8 = \base_reg + 64
    # u[j-1] at \base_reg - 56 + 8 = \base_reg - 48
    vmovsd  64(\base_reg), %xmm2          # u_jp1
    vmovsd  -48(\base_reg), %xmm3         # u_jm1
    vcmpsd  $1, %xmm3, %xmm2, %xmm2       # mask = (u_jp1 < u_jm1) in xmm2 (low 64 bits)

    # f_new = blend(1.0, f_cond, mask)
    # vblendvpd mask, src2(true_val), src1(false_val), dest
    # If mask bit set -> src2 (f_cond), else src1 (1.0)
    vmovsd  const_1_0(%rip), %xmm3        # 1.0 (false case)
    vblendvpd %xmm2, %xmm4, %xmm3, %xmm5  # xmm5 = f_new

    # m = min(m, f_new)  (m is in %xmm0)
    vminsd  %xmm5, %xmm0, %xmm0
.endm

.section .text
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    # System V AMD64 ABI:
    # rdi = n (long)
    # rsi = q (const double*)
    # rdx = flat (double*)
    # Returns void.

    mov     %rdi, %r10            # %r10 = n
    test    %r10, %r10
    jle     .Lend

    # Base pointer for cell i=0 is q + 3 cells * 56 bytes = q + 168
    lea     168(%rsi), %r9        # %r9 = base pointer for current cell i
    xor     %rcx, %rcx            # %rcx = i = 0

.Lloop_i:
    vmovsd  const_1_0(%rip), %xmm0    # m = 1.0

    # j = i-1  (cell i-1 at %r9 - 56)
    lea     -56(%r9), %r8
    INNER_LOOP %r8

    # j = i    (cell i at %r9)
    mov     %r9, %r8
    INNER_LOOP %r8

    # j = i+1  (cell i+1 at %r9 + 56)
    lea     56(%r9), %r8
    INNER_LOOP %r8

    vmovsd  %xmm0, (%rdx, %rcx, 8)    # flat[i] = m

    add     $56, %r9                  # advance base to next cell (i+1)
    inc     %rcx
    cmp     %r10, %rcx
    jl      .Lloop_i

.Lend:
    ret

.size spark_flattening, .-spark_flattening
