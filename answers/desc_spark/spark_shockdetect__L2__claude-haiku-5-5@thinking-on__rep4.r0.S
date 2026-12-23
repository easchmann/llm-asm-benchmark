/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 * System V AMD64: rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * Cell record layout (7 doubles = 56 bytes):
 *   0: density  8: u  16: v  24: w  32: p  40: gamma  48: e
 * Cell i lives at q + 7*(i+1). The loop keeps pointers to cells
 * i-1, i, i+1 in %r9, %rax, %r10.
 *
 * Uses only SSE2 scalar double instructions. No calls, no stack use.
 */

    .macro CELLC base, dst, tmp
    movapd  %xmm0, \tmp          # tmp = tiny
    maxsd   0(\base), \tmp       # tmp = max(tiny, rho)
    movsd   40(\base), \dst      # gamma
    mulsd   32(\base), \dst      # gamma * p
    divsd   \tmp, \dst           # gamma * p / max(rho, tiny)
    sqrtsd  \dst, \dst           # c
    .endm

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
    .p2align 4
spark_shockdetect:
    movsd   .Lhalf(%rip), %xmm13     # 0.5
    movsd   .Lneg01(%rip), %xmm14    # -0.1

    movq    %rdx, %r8                # r8  = shock
    movq    %rsi, %r9                # r9  = record of cell i-1 (cell -1 = q)
    leaq    56(%rsi), %rax           # rax = record of cell i   (cell 0)
    leaq    112(%rsi), %r10          # r10 = record of cell i+1 (cell 1)
    xorl    %ecx, %ecx               # rcx = i

    cmpq    %rdi, %rcx
    jge     .Ldone

.Lloop:
    # Pressures: xmm1 = p(i-1), xmm2 = p(i), xmm3 = p(i+1)
    movsd   32(%r9), %xmm1
    movsd   32(%rax), %xmm2
    movsd   32(%r10), %xmm3

    # Velocities: xmm7 = u(i-1), xmm8 = u(i+1)
    movsd   8(%r9), %xmm7
    movsd   8(%r10), %xmm8

    # Sound speeds: xmm4 = c(i-1), xmm5 = c(i), xmm6 = c(i+1)
    CELLC   %r9,  %xmm4, %xmm9
    CELLC   %rax, %xmm5, %xmm9
    CELLC   %r10, %xmm6, %xmm9

    # G = |0.5 * (p(i+1) - p(i-1))| in xmm10
    movapd  %xmm3, %xmm10
    subsd   %xmm1, %xmm10            # p+ - p-
    mulsd   %xmm13, %xmm10           # 0.5 * (p+ - p-)
    pxor    %xmm11, %xmm11
    subsd   %xmm10, %xmm11           # -x
    maxsd   %xmm11, %xmm10           # |x|  = G

    # p_min in xmm1, then 0.5 * p_min
    minsd   %xmm2, %xmm1
    minsd   %xmm3, %xmm1
    mulsd   %xmm13, %xmm1            # 0.5 * p_min

    # c_min in xmm4, then -0.1 * c_min
    minsd   %xmm5, %xmm4
    minsd   %xmm6, %xmm4
    mulsd   %xmm14, %xmm4            # -0.1 * c_min

    # D = 0.5 * (u(i+1) - u(i-1)) in xmm12
    movapd  %xmm8, %xmm12
    subsd   %xmm7, %xmm12
    mulsd   %xmm13, %xmm12

    # shock = (G >= 0.5 p_min) && (D <= -0.1 c_min)
    xorl    %edx, %edx
    xorl    %r11d, %r11d
    ucomisd %xmm1, %xmm10            # xmm10 >= xmm1 ? (false if unordered)
    setae   %dl
    ucomisd %xmm12, %xmm4            # xmm4 >= xmm12  <=>  D <= -0.1 c_min
    setae   %r11b
    andl    %r11d, %edx

    movq    %rdx, (%r8,%rcx,8)

    # Advance to the next cell
    addq    $1, %rcx
    addq    $56, %r9
    addq    $56, %rax
    addq    $56, %r10
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .p2align 3
.Lhalf:
    .double 0.5
.Lneg01:
    .double -0.1

    .section .note.GNU-stack,"",@progbits
