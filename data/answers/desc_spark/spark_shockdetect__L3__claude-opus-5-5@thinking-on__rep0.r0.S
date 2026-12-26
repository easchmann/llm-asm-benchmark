# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q, xmm0 = tiny, rdx = shock

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .Lhalf(%rip), %xmm13      # 0.5
    movsd   .Lmtenth(%rip), %xmm14    # -0.1
    movsd   .Labsmask(%rip), %xmm15   # abs mask (low qword)

    xorl    %ecx, %ecx                # i = 0
    movq    %rsi, %r8                 # r8 -> cell i-1

.Lloop:
    # ---- sound speed of cell i-1 -> xmm3
    movsd   0(%r8), %xmm1
    maxsd   %xmm0, %xmm1              # rho < tiny ? tiny : rho
    movsd   40(%r8), %xmm3
    mulsd   32(%r8), %xmm3            # gamma*p
    divsd   %xmm1, %xmm3
    sqrtsd  %xmm3, %xmm3

    # ---- sound speed of cell i -> xmm4
    movsd   56(%r8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   96(%r8), %xmm4
    mulsd   88(%r8), %xmm4
    divsd   %xmm1, %xmm4
    sqrtsd  %xmm4, %xmm4

    # ---- sound speed of cell i+1 -> xmm5
    movsd   112(%r8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   152(%r8), %xmm5
    mulsd   144(%r8), %xmm5
    divsd   %xmm1, %xmm5
    sqrtsd  %xmm5, %xmm5

    # cmin
    minsd   %xmm4, %xmm3
    minsd   %xmm5, %xmm3              # xmm3 = cmin

    # pmin
    movsd   32(%r8), %xmm6            # pL
    movsd   144(%r8), %xmm7           # pR
    movsd   %xmm6, %xmm8
    minsd   88(%r8), %xmm8
    minsd   %xmm7, %xmm8              # xmm8 = pmin

    # cond1: 0.5*|pR-pL| >= 0.5*pmin
    subsd   %xmm6, %xmm7
    andpd   %xmm15, %xmm7
    mulsd   %xmm13, %xmm7
    mulsd   %xmm13, %xmm8
    xorl    %eax, %eax
    ucomisd %xmm8, %xmm7
    setae   %al

    # cond2: 0.5*(uR-uL) <= -0.1*cmin
    movsd   120(%r8), %xmm9           # uR
    subsd   8(%r8), %xmm9             # uR - uL
    mulsd   %xmm13, %xmm9
    mulsd   %xmm14, %xmm3             # -0.1*cmin
    xorl    %r9d, %r9d
    ucomisd %xmm9, %xmm3              # rhs >= du ?
    setae   %r9b

    andl    %r9d, %eax
    movq    %rax, (%rdx,%rcx,8)

    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lhalf:
    .double 0.5
.Lmtenth:
    .double -0.1

    .section .note.GNU-stack,"",@progbits
