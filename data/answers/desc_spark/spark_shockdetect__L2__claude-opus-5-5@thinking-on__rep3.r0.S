# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r8                 # pointer to cell i-1
    xorq    %rcx, %rcx                # i = 0
    movsd   .Lhalf(%rip), %xmm13
    movsd   .Lmtenth(%rip), %xmm14
    movsd   .Labsmask(%rip), %xmm15

.Lloop:
    # sound speed of left cell (i-1)
    movsd   0(%r8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   40(%r8), %xmm2
    mulsd   32(%r8), %xmm2
    divsd   %xmm1, %xmm2
    sqrtsd  %xmm2, %xmm2              # c_{i-1}

    # center cell (i)
    movsd   56(%r8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   96(%r8), %xmm3
    mulsd   88(%r8), %xmm3
    divsd   %xmm1, %xmm3
    sqrtsd  %xmm3, %xmm3              # c_i

    # right cell (i+1)
    movsd   112(%r8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   152(%r8), %xmm4
    mulsd   144(%r8), %xmm4
    divsd   %xmm1, %xmm4
    sqrtsd  %xmm4, %xmm4              # c_{i+1}

    minsd   %xmm3, %xmm2
    minsd   %xmm4, %xmm2              # c_min

    # p_min
    movsd   32(%r8), %xmm5
    minsd   88(%r8), %xmm5
    minsd   144(%r8), %xmm5

    # D = 0.5*(u_{i+1} - u_{i-1})
    movsd   120(%r8), %xmm6
    subsd   8(%r8), %xmm6
    mulsd   %xmm13, %xmm6

    # G = |0.5*(p_{i+1} - p_{i-1})|
    movsd   144(%r8), %xmm7
    subsd   32(%r8), %xmm7
    mulsd   %xmm13, %xmm7
    andpd   %xmm15, %xmm7

    # t1 = 0.5*p_min ; cond1: G >= t1
    mulsd   %xmm13, %xmm5
    xorl    %eax, %eax
    ucomisd %xmm5, %xmm7
    setae   %al

    # t2 = -0.1*c_min ; cond2: t2 >= D
    mulsd   %xmm14, %xmm2
    xorl    %r9d, %r9d
    ucomisd %xmm6, %xmm2
    setae   %r9b

    andl    %r9d, %eax
    movq    %rax, (%rdx,%rcx,8)

    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lhalf:
    .double 0.5
.Lmtenth:
    .double -0.1

    .section .note.GNU-stack,"",@progbits
