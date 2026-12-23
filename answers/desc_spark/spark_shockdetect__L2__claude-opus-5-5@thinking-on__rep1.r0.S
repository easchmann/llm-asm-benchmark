    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .Lhalf(%rip), %xmm14
    movsd   .Lmtenth(%rip), %xmm15
    movq    .Labsmask(%rip), %xmm13

    xorq    %rcx, %rcx              # i = 0
    movq    %rsi, %r8               # r8 -> cell i-1

.Lloop:
    # sound speed c_{i-1} -> xmm1
    movsd   40(%r8), %xmm1
    mulsd   32(%r8), %xmm1
    movsd   (%r8), %xmm4
    maxsd   %xmm0, %xmm4
    divsd   %xmm4, %xmm1
    sqrtsd  %xmm1, %xmm1

    # c_i -> xmm2
    movsd   96(%r8), %xmm2
    mulsd   88(%r8), %xmm2
    movsd   56(%r8), %xmm4
    maxsd   %xmm0, %xmm4
    divsd   %xmm4, %xmm2
    sqrtsd  %xmm2, %xmm2

    # c_{i+1} -> xmm3
    movsd   152(%r8), %xmm3
    mulsd   144(%r8), %xmm3
    movsd   112(%r8), %xmm4
    maxsd   %xmm0, %xmm4
    divsd   %xmm4, %xmm3
    sqrtsd  %xmm3, %xmm3

    # c_min
    minsd   %xmm2, %xmm1
    minsd   %xmm3, %xmm1            # xmm1 = c_min
    mulsd   %xmm15, %xmm1           # xmm1 = -0.1*c_min

    # p_min
    movsd   32(%r8), %xmm5
    minsd   88(%r8), %xmm5
    minsd   144(%r8), %xmm5         # xmm5 = p_min
    mulsd   %xmm14, %xmm5           # xmm5 = 0.5*p_min

    # D = 0.5*(u_{i+1} - u_{i-1})
    movsd   120(%r8), %xmm6
    subsd   8(%r8), %xmm6
    mulsd   %xmm14, %xmm6

    # G = |0.5*(p_{i+1} - p_{i-1})|
    movsd   144(%r8), %xmm7
    subsd   32(%r8), %xmm7
    mulsd   %xmm14, %xmm7
    andpd   %xmm13, %xmm7

    # cond1: G >= 0.5*p_min
    ucomisd %xmm5, %xmm7
    setae   %al
    # cond2: -0.1*c_min >= D
    ucomisd %xmm6, %xmm1
    setae   %r9b
    andb    %r9b, %al
    movzbq  %al, %rax
    movq    %rax, (%rdx,%rcx,8)

    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align  8
.Lhalf:
    .double 0.5
.Lmtenth:
    .double -0.1
.Labsmask:
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
