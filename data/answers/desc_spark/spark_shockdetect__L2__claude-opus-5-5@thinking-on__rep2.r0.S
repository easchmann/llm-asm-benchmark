    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lhalf:
    .double 0.5
.Lnegtenth:
    .double -0.1

    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock
spark_shockdetect:
    xorq    %rcx, %rcx
    movq    %rsi, %r8               # r8 -> cell i-1
    movsd   .Lhalf(%rip), %xmm9
    movsd   .Lnegtenth(%rip), %xmm10
    movapd  .Labsmask(%rip), %xmm11
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    # c_{i-1} -> xmm3
    movsd   0(%r8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   40(%r8), %xmm3
    mulsd   32(%r8), %xmm3
    divsd   %xmm1, %xmm3
    sqrtsd  %xmm3, %xmm3

    # c_i -> xmm4
    movsd   56(%r8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   96(%r8), %xmm4
    mulsd   88(%r8), %xmm4
    divsd   %xmm1, %xmm4
    sqrtsd  %xmm4, %xmm4

    # c_{i+1} -> xmm5
    movsd   112(%r8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   152(%r8), %xmm5
    mulsd   144(%r8), %xmm5
    divsd   %xmm1, %xmm5
    sqrtsd  %xmm5, %xmm5

    # c_min
    minsd   %xmm4, %xmm3
    minsd   %xmm5, %xmm3

    # p_min
    movsd   32(%r8), %xmm6
    minsd   88(%r8), %xmm6
    minsd   144(%r8), %xmm6

    # G = |0.5*(p_{i+1} - p_{i-1})|
    movsd   144(%r8), %xmm7
    subsd   32(%r8), %xmm7
    mulsd   %xmm9, %xmm7
    andpd   %xmm11, %xmm7

    # threshold 0.5*p_min
    mulsd   %xmm9, %xmm6

    # D = 0.5*(u_{i+1} - u_{i-1})
    movsd   120(%r8), %xmm8
    subsd   8(%r8), %xmm8
    mulsd   %xmm9, %xmm8

    # -0.1*c_min
    mulsd   %xmm10, %xmm3

    # G >= 0.5*p_min
    ucomisd %xmm6, %xmm7
    setae   %al
    # -0.1*c_min >= D
    ucomisd %xmm8, %xmm3
    setae   %r9b
    andb    %r9b, %al
    movzbl  %al, %eax
    movq    %rax, (%rdx,%rcx,8)

    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect
    .section .note.GNU-stack,"",@progbits
