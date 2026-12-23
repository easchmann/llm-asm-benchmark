/* spark_flattening(long n, const double *q, double *flat)
 * x86-64 SysV, GNU as (AT&T). Uses SSE2 scalar ops only.
 */
    .text
    .globl spark_flattening
    .type  spark_flattening, @function

/* Computes f_j for the cell whose record starts at %r8 (cell j).
 * Result in %xmm0. Clobbers %xmm0-%xmm6.
 * Expects %xmm8 = 0.85-0.75, %xmm9 = 0.75-0.25.
 * Cell layout: +0 rho, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 e.
 * Cell stride is 56 bytes.
 */
    .macro FLUXF
        movsd   88(%r8), %xmm0          # p_{j+1}
        subsd   -24(%r8), %xmm0         # - p_{j-1}
        andpd   absmask(%rip), %xmm0    # xmm0 = Dp_j
        movsd   144(%r8), %xmm1         # p_{j+2}
        subsd   -80(%r8), %xmm1         # - p_{j-2}
        andpd   absmask(%rip), %xmm1
        movsd   eta(%rip), %xmm2
        maxsd   %xmm1, %xmm2            # den = max(eta, |p_{j+2}-p_{j-2}|)
        movapd  %xmm0, %xmm3
        divsd   %xmm2, %xmm3            # xmm3 = b_j
        movsd   32(%r8), %xmm4          # p_j
        mulsd   40(%r8), %xmm4          # gamma_j * p_j
        movapd  %xmm0, %xmm5
        divsd   %xmm4, %xmm5            # xmm5 = Z_j
        movsd   c085(%rip), %xmm6       # 0.85
        subsd   %xmm3, %xmm6            # 0.85 - b
        divsd   %xmm8, %xmm6            # / (0.85-0.75)
        minsd   one(%rip), %xmm6
        maxsd   zero(%rip), %xmm6       # xmm6 = a_j
        movsd   c075(%rip), %xmm4       # 0.75
        subsd   %xmm5, %xmm4            # 0.75 - Z
        divsd   %xmm9, %xmm4            # / (0.75-0.25)
        minsd   one(%rip), %xmm4
        maxsd   %xmm4, %xmm6            # xmm6 = max(a_j, min(1, ...))
        movsd   -48(%r8), %xmm0         # u_{j-1}
        ucomisd 64(%r8), %xmm0          # compare u_{j-1} with u_{j+1}
        ja      .Lfa\@                  # taken iff u_{j+1} < u_{j-1} (ordered)
        movsd   one(%rip), %xmm0        # f_j = 1
        jmp     .Lfb\@
.Lfa\@:
        movapd  %xmm6, %xmm0            # f_j = computed value
.Lfb\@:
    .endm

spark_flattening:
    testq   %rdi, %rdi
    jle     .Lret                       # nothing to do if n <= 0

    # Constants computed at run time so they match the spec exactly
    movsd   c085(%rip), %xmm8
    subsd   c075(%rip), %xmm8           # xmm8 = 0.85 - 0.75
    movsd   c075(%rip), %xmm9
    subsd   c025(%rip), %xmm9           # xmm9 = 0.75 - 0.25

    movq    %rdi, %r11                  # loop counter = n
    movq    %rdx, %r10                  # output pointer = flat

    # f_{-1}: cell -1 is at q + 56*2 = q+112
    leaq    112(%rsi), %r8
    FLUXF
    movapd  %xmm0, %xmm10               # prev = f_{-1}

    # f_0: cell 0 is at q + 56*3 = q+168
    leaq    168(%rsi), %r8
    FLUXF
    movapd  %xmm0, %xmm11               # cur = f_0

    # r8 now points at cell 1 (q+224): next iteration computes f_{i+1}
    leaq    224(%rsi), %r8
.Lloop:
    FLUXF                               # xmm0 = next = f_{i+1}
    movapd  %xmm10, %xmm1
    minsd   %xmm11, %xmm1               # min(prev, cur)
    minsd   %xmm0, %xmm1                # min(prev, cur, next)
    movsd   %xmm1, (%r10)               # flat[i]
    movapd  %xmm11, %xmm10              # prev = cur
    movapd  %xmm0, %xmm11               # cur = next
    addq    $56, %r8
    addq    $8, %r10
    decq    %r11
    jnz     .Lloop

.Lret:
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
absmask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
c085:    .double 0.85
c075:    .double 0.75
c025:    .double 0.25
one:     .double 1.0
zero:    .double 0.0
eta:     .double 1e-99

    .section .note.GNU-stack,"",@progbits
