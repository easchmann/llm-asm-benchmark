# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

.globl spark_shockdetect
.text
spark_shockdetect:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    subq    $8, %rsp
    movsd   %xmm0, 0(%rsp)      # save tiny

    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx          # i = 0

.Lloop:
    # index for cell i-1 -> (i-1)+1 = i
    # index for cell i   -> i+1
    # index for cell i+1 -> i+2
    movq    %rcx, %r10
    leaq    1(%rcx), %r11
    leaq    2(%rcx), %rax

    imulq   $56, %r10, %r10
    addq    %rsi, %r10            # base = q + 56*i   (cell i-1)
    imulq   $56, %r11, %r11
    addq    %rsi, %r11            # base = q + 56*(i+1) (cell i)
    imulq   $56, %rax, %rax
    addq    %rsi, %rax            # base = q + 56*(i+2) (cell i+1)

    movsd   32(%r10), %xmm1        # p(i-1)
    movsd   32(%r11), %xmm2        # p(i)
    movsd   32(%rax), %xmm3        # p(i+1)

    movsd   8(%r10), %xmm4         # u(i-1)
    movsd   8(%rax), %xmm5         # u(i+1)

    # condition 1
    movsd   %xmm3, %xmm6
    subsd   %xmm1, %xmm6
    movq    %xmm6, %r12
    movabsq $0x7fffffffffffffff, %r13
    andq    %r13, %r12
    movq    %r12, %xmm6            # |p(i+1)-p(i-1)|
    mulsd   .Lhalf(%rip), %xmm6    # 0.5*|diff|

    movsd   %xmm1, %xmm7
    minsd   %xmm2, %xmm7
    minsd   %xmm3, %xmm7
    mulsd   .Lhalf(%rip), %xmm7    # 0.5*minp

    xorq    %r14, %r14
    ucomisd %xmm7, %xmm6           # cmp xmm6 vs xmm7 -> need xmm6>=xmm7
    jb      .Lcond1done
    movq    $1, %r14
.Lcond1done:

    testq   %r14, %r14
    jz      .Lshock0

    movsd   0(%rsp), %xmm0          # tiny

    movsd   (%r10), %xmm8
    movsd   %xmm0, %xmm9
    maxsd   %xmm8, %xmm9
    movsd   40(%r10), %xmm10
    mulsd   32(%r10), %xmm10
    divsd   %xmm9, %xmm10
    sqrtsd  %xmm10, %xmm10          # cs(i-1)

    movsd   (%r11), %xmm8
    movsd   %xmm0, %xmm9
    maxsd   %xmm8, %xmm9
    movsd   40(%r11), %xmm11
    mulsd   32(%r11), %xmm11
    divsd   %xmm9, %xmm11
    sqrtsd  %xmm11, %xmm11          # cs(i)

    movsd   (%rax), %xmm8
    movsd   %xmm0, %xmm9
    maxsd   %xmm8, %xmm9
    movsd   40(%rax), %xmm12
    mulsd   32(%rax), %xmm12
    divsd   %xmm9, %xmm12
    sqrtsd  %xmm12, %xmm12          # cs(i+1)

    movsd   %xmm10, %xmm13
    minsd   %xmm11, %xmm13
    minsd   %xmm12, %xmm13          # mincs
    mulsd   .Lneg_tenth(%rip), %xmm13  # -0.1*mincs

    movsd   %xmm5, %xmm14
    subsd   %xmm4, %xmm14
    mulsd   .Lhalf(%rip), %xmm14    # 0.5*(u(i+1)-u(i-1))

    xorq    %r14, %r14
    ucomisd %xmm14, %xmm13          # compare xmm13 vs xmm14 -> need xmm14<=xmm13
    jbe     .Lcond2true
    jmp     .Lcond2false
.Lcond2true:
    movq    $1, %r14
.Lcond2false:

    testq   %r14, %r14
    jz      .Lshock0
    movq    $1, (%rdx,%rcx,8)
    jmp     .Lnext

.Lshock0:
    movq    $0, (%rdx,%rcx,8)

.Lnext:
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    addq    $8, %rsp
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.section .rodata
.align 8
.Lhalf:
    .double 0.5
.Lneg_tenth:
    .double -0.1
