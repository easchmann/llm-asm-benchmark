.code64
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
    # \base_reg points to start of cell j (7 doubles = 56 bytes)
    # Offsets: density 0, u 8, v 16, w 24, pressure 32, gamma 40, ie 48

    # d1 = |p[j+1] - p[j-1]|
    # p[j+1] at +56+32 = +88
    # p[j-1] at -56+32 = -24
    vmovsd  88(\base_reg), %xmm1
    vmovsd  -24(\base_reg), %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vandpd  %xmm7, %xmm1, %xmm1          # abs mask in xmm7
    vmovapd %xmm1, %xmm4                 # d1 in xmm4 (copy via 128-bit move)

    # d2 = |p[j+2] - p[j-2]|
    # p[j+2] at +112+32 = +144
    # p[j-2] at -112+32 = -80
    vmovsd  144(\base_reg), %xmm2
    vmovsd  -80(\base_reg), %xmm3
    vsubsd  %xmm3, %xmm2, %xmm2
    vandpd  %xmm7, %xmm2, %xmm2          # d2 in xmm2

    # beta = d1 / max(d2, 1e-99)
    vmaxsd  %xmm8, %xmm2, %xmm2          # const_1e_99 in xmm8
    vdivsd  %xmm2, %xmm4, %xmm1          # beta in xmm1

    # z = d1 / (gamma[j] * p[j])
    # gamma at 40, p at 32
    vmovsd  40(\base_reg), %xmm2         # gamma_j
    vmovsd  32(\base_reg), %xmm3         # p_j
    vmulsd  %xmm3, %xmm2, %xmm2          # gamma_j * p_j
    vdivsd  %xmm2, %xmm4, %xmm4          # z in xmm4 (overwrite d1)

    # f = max(0, min(1, (0.85 - beta) / 0.10)) = max(0, min(1, 8.5 - 10*beta))
    vmulsd  %xmm9, %xmm1, %xmm1          # const_10 in xmm9
    vsubsd  %xmm1, %xmm10, %xmm5         # const_8_5 in xmm10, 8.5 - 10*beta
    vmaxsd  %xmm11, %xmm5, %xmm5         # const_0_0 in xmm11
    vminsd  %xmm12, %xmm5, %xmm5         # const_1_0 in xmm12, f in xmm5

    # f2 = min(1, (0.75 - z) / 0.50) = min(1, 1.5 - 2*z)
    vmulsd  %xmm13, %xmm4, %xmm2         # const_2 in xmm13
    vsubsd  %xmm2, %xmm14, %xmm3         # const_1_5 in xmm14
    vminsd  %xmm12, %xmm3, %xmm3         # f2 in xmm3

    # f_cond = max(f, f2)
    vmaxsd  %xmm5, %xmm3, %xmm4          # f_cond in xmm4

    # condition: u[j+1] < u[j-1]
    # u at offset 8
    # u[j+1] at +56+8 = +64
    # u[j-1] at -56+8 = -48
    vmovsd  64(\base_reg), %xmm2         # u_jp1
    vmovsd  -48(\base_reg), %xmm3        # u_jm1
    vcmpsd  $1, %xmm2, %xmm3, %xmm2      # mask = (u_jp1 < u_jm1) in xmm2

    # f_new = blend(1.0, f_cond, mask)
    # vblendvpd uses implicit mask in %xmm0
    vmovapd %xmm2, %xmm0                 # move mask to xmm0
    vblendvpd %xmm4, %xmm12, %xmm5       # xmm12=1.0 (false), xmm4=f_cond (true), result in xmm5

    # m = min(m, f_new)  (m in %xmm6)
    vminsd  %xmm6, %xmm5, %xmm6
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

    # Load all constants into XMM registers (using SSE moves for compatibility)
    movsd   const_1e_99(%rip), %xmm8
    movsd   const_10(%rip), %xmm9
    movsd   const_8_5(%rip), %xmm10
    movsd   const_2(%rip), %xmm13
    movsd   const_1_5(%rip), %xmm14
    movsd   const_1_0(%rip), %xmm12
    movsd   const_0_0(%rip), %xmm11
    movdqa  abs_mask(%rip), %xmm7

    mov     %rdi, %r10            # %r10 = n
    test    %r10, %r10
    jle     .Lend

    # Base pointer for cell i=0 is q + 3 cells * 56 bytes = q + 168
    lea     168(%rsi), %r9        # %r9 = base pointer for current cell i
    xor     %rcx, %rcx            # %rcx = i = 0

.Lloop_i:
    movsd   %xmm12, %xmm6         # m = 1.0 (const_1_0 in xmm12) -> xmm6

    # j = i-1  (cell i-1 at %r9 - 56)
    lea     -56(%r9), %r8
    INNER_LOOP %r8

    # j = i    (cell i at %r9)
    mov     %r9, %r8
    INNER_LOOP %r8

    # j = i+1  (cell i+1 at %r9 + 56)
    lea     56(%r9), %r8
    INNER_LOOP %r8

    vmovsd  %xmm6, (%rdx, %rcx, 8)    # flat[i] = m

    add     $56, %r9                  # advance base to next cell (i+1)
    inc     %rcx
    cmp     %r10, %rcx
    jl      .Lloop_i

.Lend:
    ret

.size spark_flattening, .-spark_flattening
