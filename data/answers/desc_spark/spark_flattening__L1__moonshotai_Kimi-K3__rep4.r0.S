    .file   "spark_flattening.S"

    .macro COMPUTE_F dst
    # d1 = abs(p[j+1] - p[j-1])
    movsd   88(%r8), %xmm3
    subsd   -24(%r8), %xmm3
    andpd   .LC_absmask(%rip), %xmm3

    # d2 = abs(p[j+2] - p[j-2])
    movsd   144(%r8), %xmm4
    subsd   -80(%r8), %xmm4
    andpd   .LC_absmask(%rip), %xmm4
    maxsd   .LC_tiny(%rip), %xmm4

    # beta = d1 / max(d2, 1e-99)
    movapd  %xmm3, %xmm7
    divsd   %xmm4, %xmm7

    # z = d1 / (gamma[j] * p[j])
    movsd   40(%r8), %xmm4
    mulsd   32(%r8), %xmm4
    divsd   %xmm4, %xmm3

    # f = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
    movapd  %xmm11, \dst
    subsd   %xmm7, \dst
    divsd   %xmm12, \dst
    minsd   %xmm9, \dst
    maxsd   %xmm10, \dst

    # tmp = min(1, (0.75 - z) / (0.75 - 0.25))
    movapd  %xmm13, %xmm5
    subsd   %xmm3, %xmm5
    divsd   %xmm14, %xmm5
    minsd   %xmm9, %xmm5
    maxsd   %xmm5, \dst

    # Select max(f,tmp) if u[j+1] < u[j-1], otherwise select 1.
    movsd   64(%r8), %xmm6          # u[j+1]
    movsd   -48(%r8), %xmm7         # u[j-1]
    cmpltsd %xmm7, %xmm6            # mask: u[j+1] < u[j-1]
    andpd   %xmm6, \dst             # value if comparison is true
    andnpd  %xmm9, %xmm6            # one if comparison is false
    orpd    %xmm6, \dst
    .endm


    .text
    .p2align 4
    .globl  spark_flattening
    .type   spark_flattening, @function
spark_flattening:
    .cfi_startproc

    testq   %rdi, %rdi
    jle     .Ldone

    # Constants:
    # xmm9  = 1.0
    # xmm10 = 0.0
    # xmm11 = 0.85
    # xmm12 = 0.85 - 0.75
    # xmm13 = 0.75
    # xmm14 = 0.75 - 0.25
    movsd   .LC_one(%rip), %xmm9
    pxor    %xmm10, %xmm10
    movsd   .LC_c085(%rip), %xmm11
    movsd   .LC_c075(%rip), %xmm13
    movapd  %xmm11, %xmm12
    subsd   %xmm13, %xmm12
    movapd  %xmm13, %xmm14
    subsd   .LC_c025(%rip), %xmm14

    movq    %rdi, %rcx              # outer-loop count = n

    # Every inner value F[j] is independent of i.  Keep three
    # consecutive values in xmm0/xmm1/xmm2 and compute each F[j] once.
    # r8 initially addresses cell j = -1, whose physical index is 2.
    leaq    112(%rsi), %r8

    # xmm0 = F[-1]
    COMPUTE_F %xmm0
    addq    $56, %r8

    # xmm1 = F[0]
    COMPUTE_F %xmm1
    addq    $56, %r8

    .p2align 4
.Louter_loop:
    # xmm2 = F[i+1]
    COMPUTE_F %xmm2

    # flat[i] = min(F[i-1], F[i], F[i+1])
    movapd  %xmm0, %xmm3
    minsd   %xmm1, %xmm3
    minsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdx)

    # Shift the sliding three-cell window.
    movapd  %xmm1, %xmm0
    movapd  %xmm2, %xmm1

    addq    $56, %r8
    addq    $8, %rdx
    subq    $1, %rcx
    jne     .Louter_loop

.Ldone:
    ret
    .cfi_endproc
    .size   spark_flattening, .-spark_flattening


    .section .rodata
    .p2align 4
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0
.LC_one:
    .double 1.0
.LC_c085:
    .double 0.85
.LC_c075:
    .double 0.75
.LC_c025:
    .double 0.25
.LC_tiny:
    .double 1.0e-99

    .section .note.GNU-stack,"",@progbits
