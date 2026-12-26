    .text
    .globl spark_shockdetect
    .type   spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
# cell i base address = q + 56*(i+1);  offsets: 0 rho, 8 u, 16 v, 24 w,
#                                               32 p, 40 gamma, 48 eint

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %rbp

    movapd  %xmm0, %xmm7                # tiny
    movsd   .Lhalf(%rip),  %xmm8        # 0.5
    movsd   .Lptone(%rip), %xmm9        # 0.1
    movapd  .Labs(%rip),  %xmm15        # abs mask

    # ---- cell -1 : p, c ----
    movsd   32(%rsi), %xmm1             # p[-1]
    movsd   40(%rsi), %xmm2             # gamma[-1]
    movsd     (%rsi), %xmm3             # rho[-1]
    mulsd   %xmm1, %xmm2
    maxsd   %xmm7, %xmm3
    divsd   %xmm3, %xmm2
    sqrtsd  %xmm2, %xmm2
    movapd  %xmm1, %xmm10               # p[i-1]
    movapd  %xmm2, %xmm11               # c[i-1]

    # ---- cell 0 : p, c ----
    movsd   88(%rsi), %xmm1             # p[0]   (56+32)
    movsd   96(%rsi), %xmm2             # gamma[0]
    movsd   56(%rsi), %xmm3             # rho[0]
    mulsd   %xmm1, %xmm2
    maxsd   %xmm7, %xmm3
    divsd   %xmm3, %xmm2
    sqrtsd  %xmm2, %xmm2
    movapd  %xmm1, %xmm12               # p[i]
    movapd  %xmm2, %xmm13               # c[i]

    xorl    %ecx, %ecx                  # i = 0
    leaq    56(%rsi), %rbx              # base of cell i

.Lloop:
    # ---- cell i+1 : p, c ----
    movsd   88(%rbx), %xmm1             # p[i+1]
    movsd   96(%rbx), %xmm2             # gamma[i+1]
    movsd   56(%rbx), %xmm3             # rho[i+1]
    mulsd   %xmm1, %xmm2
    maxsd   %xmm7, %xmm3
    divsd   %xmm3, %xmm2
    sqrtsd  %xmm2, %xmm2                # xmm1 = p[i+1], xmm2 = c[i+1]

    # pmin
    movapd  %xmm10, %xmm4
    minsd   %xmm12, %xmm4
    minsd   %xmm1,  %xmm4

    # cmin
    movapd  %xmm11, %xmm5
    minsd   %xmm13, %xmm5
    minsd   %xmm2,  %xmm5

    # grad = |0.5*(p[i+1]-p[i-1])|
    movapd  %xmm1,  %xmm6
    subsd   %xmm10, %xmm6
    mulsd   %xmm8,  %xmm6
    andpd   %xmm15, %xmm6

    # div = 0.5*(u[i+1]-u[i-1])
    movsd   64(%rbx), %xmm14            # u[i+1]  (56+8)
    subsd  -48(%rbx), %xmm14            # u[i-1]  (-56+8)
    mulsd   %xmm8,    %xmm14

    # thresholds
    mulsd   %xmm8, %xmm4                # 0.5*pmin
    mulsd   %xmm9, %xmm5                # 0.1*cmin
    xorpd   .Lsgn(%rip), %xmm5          # -(0.1*cmin)

    # grad >= 0.5*pmin  &&  -(0.1*cmin) >= div
    cmpsd   $5, %xmm4,  %xmm6
    cmpsd   $5, %xmm14, %xmm5
    andpd   %xmm5, %xmm6
    movq    %xmm6, %rbp
    xorl    %eax, %eax
    testq   %rbp, %rbp
    setne   %al
    movzbl  %al, %eax
    movq    %rax, (%rdx,%rcx,8)

    # slide window
    movapd  %xmm12, %xmm10
    movapd  %xmm13, %xmm11
    movapd  %xmm1,  %xmm12
    movapd  %xmm2,  %xmm13

    addq    $56, %rbx
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

    popq    %rbp
    popq    %rbx
.Ldone:
    ret

    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Labs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lsgn:
    .quad   0x8000000000000000
    .quad   0x8000000000000000
.Lhalf:
    .double 0.5
.Lptone:
    .double 0.1

    .section .note.GNU-stack,"",@progbits
