# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
# rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux

        .section .rodata
        .align 8
.Lhalf: .double 0.5

        .text
        .globl spark_riemann
        .type spark_riemann, @function

# stack layout: UL 0..32, FL 40..72, UR 80..112, FR 120..152
.macro SIDE P, B
        movsd   0(\P), %xmm1            # rho
        movsd   8(\P), %xmm2            # u
        movsd   16(\P), %xmm3           # v
        movsd   24(\P), %xmm4           # w
        movsd   32(\P), %xmm5           # p
        movsd   %xmm1, \B(%rsp)
        movapd  %xmm1, %xmm6
        mulsd   %xmm2, %xmm6            # rho*u
        movsd   %xmm6, \B+8(%rsp)
        movsd   %xmm6, \B+40(%rsp)
        movapd  %xmm1, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm7, \B+16(%rsp)
        movapd  %xmm1, %xmm7
        mulsd   %xmm4, %xmm7
        movsd   %xmm7, \B+24(%rsp)
        movapd  %xmm2, %xmm7
        mulsd   %xmm2, %xmm7
        movapd  %xmm3, %xmm8
        mulsd   %xmm3, %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm4, %xmm8
        mulsd   %xmm4, %xmm8
        addsd   %xmm8, %xmm7
        movsd   .Lhalf(%rip), %xmm8
        mulsd   %xmm1, %xmm8
        mulsd   %xmm7, %xmm8
        addsd   48(\P), %xmm8           # E
        movsd   %xmm8, \B+32(%rsp)
        movapd  %xmm6, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm5, %xmm7
        movsd   %xmm7, \B+48(%rsp)
        movapd  %xmm6, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm7, \B+56(%rsp)
        movapd  %xmm6, %xmm7
        mulsd   %xmm4, %xmm7
        movsd   %xmm7, \B+64(%rsp)
        addsd   %xmm5, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, \B+72(%rsp)
.endm

.macro TINYCHK M
        movsd   \M, %xmm1
        ucomisd %xmm15, %xmm1
        jbe     1f
        ucomisd %xmm1, %xmm0
        ja      .Lzero
1:
.endm

spark_riemann:
        subq    $168, %rsp
        incq    %rdi                    # n+1 faces
        addq    $56, %rsi               # R = qm cell 0
        xorpd   %xmm15, %xmm15

.Lloop:
        TINYCHK 0(%rdx)
        TINYCHK 0(%rsi)
        TINYCHK 32(%rdx)
        TINYCHK 32(%rsi)

        # sound speeds
        movsd   40(%rdx), %xmm1
        mulsd   32(%rdx), %xmm1
        divsd   0(%rdx), %xmm1
        sqrtsd  %xmm1, %xmm1            # cL
        movsd   8(%rdx), %xmm10
        movapd  %xmm10, %xmm11
        subsd   %xmm1, %xmm10           # uL-cL
        addsd   %xmm1, %xmm11           # uL+cL
        movsd   40(%rsi), %xmm1
        mulsd   32(%rsi), %xmm1
        divsd   0(%rsi), %xmm1
        sqrtsd  %xmm1, %xmm1            # cR
        movsd   8(%rsi), %xmm12
        movapd  %xmm12, %xmm13
        subsd   %xmm1, %xmm12
        addsd   %xmm1, %xmm13
        minsd   %xmm12, %xmm10          # SL
        maxsd   %xmm13, %xmm11          # SR

        SIDE    %rdx, 0
        SIDE    %rsi, 80

        testq   %r8, %r8
        jz      .Lhllc
        movq    (%rcx), %rax
        orq     8(%rcx), %rax
        jz      .Lhllc

        # HLLE
        ucomisd %xmm15, %xmm10
        ja      .LcopyL
        ucomisd %xmm11, %xmm15
        ja      .LcopyR
        movapd  %xmm11, %xmm12
        mulsd   %xmm10, %xmm12          # SR*SL
        movapd  %xmm11, %xmm13
        subsd   %xmm10, %xmm13          # SR-SL
        .irp v,0,8,16,24,32
        movsd   40+\v(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        movsd   120+\v(%rsp), %xmm2
        mulsd   %xmm10, %xmm2
        subsd   %xmm2, %xmm1
        movsd   80+\v(%rsp), %xmm3
        subsd   \v(%rsp), %xmm3
        mulsd   %xmm12, %xmm3
        addsd   %xmm3, %xmm1
        divsd   %xmm13, %xmm1
        movsd   %xmm1, \v(%r9)
        .endr
        jmp     .Lnext

.Lhllc:
        ucomisd %xmm15, %xmm10
        jae     .LcopyL
        movapd  %xmm11, %xmm1
        subsd   8(%rsi), %xmm1          # SR-uR
        movapd  %xmm10, %xmm2
        subsd   8(%rdx), %xmm2          # SL-uL
        movsd   88(%rsp), %xmm3
        mulsd   %xmm1, %xmm3
        movsd   8(%rsp), %xmm4
        mulsd   %xmm2, %xmm4
        subsd   %xmm4, %xmm3
        addsd   32(%rdx), %xmm3
        subsd   32(%rsi), %xmm3         # numerator
        movsd   0(%rsi), %xmm5
        mulsd   %xmm1, %xmm5
        movsd   0(%rdx), %xmm6
        mulsd   %xmm2, %xmm6            # rhoL*(SL-uL)
        subsd   %xmm6, %xmm5
        divsd   %xmm5, %xmm3            # qs
        movapd  %xmm3, %xmm7
        subsd   8(%rdx), %xmm7
        mulsd   %xmm6, %xmm7
        addsd   32(%rdx), %xmm7         # ps

        ucomisd %xmm15, %xmm3
        jae     .LuseL
        ucomisd %xmm15, %xmm11
        jae     .LuseR
        jmp     .LcopyR
.LuseL:
        movq    %rdx, %rax
        leaq    0(%rsp), %r10
        movapd  %xmm10, %xmm8
        movapd  %xmm2, %xmm9
        jmp     .Lstar
.LuseR:
        movq    %rsi, %rax
        leaq    80(%rsp), %r10
        movapd  %xmm11, %xmm8
        movapd  %xmm1, %xmm9
.Lstar:
        # xmm8=S, xmm9=S-uK, xmm3=qs, xmm7=ps
        movapd  %xmm8, %xmm12
        subsd   %xmm3, %xmm12           # d
        movsd   0(%r10), %xmm1
        mulsd   %xmm9, %xmm1
        divsd   %xmm12, %xmm1           # Us0
        movapd  %xmm1, %xmm2
        mulsd   %xmm3, %xmm2            # Us1
        movsd   16(%r10), %xmm4
        mulsd   %xmm9, %xmm4
        divsd   %xmm12, %xmm4           # Us2
        movsd   24(%r10), %xmm5
        mulsd   %xmm9, %xmm5
        divsd   %xmm12, %xmm5           # Us3
        movsd   32(%r10), %xmm6
        mulsd   %xmm9, %xmm6
        divsd   %xmm12, %xmm6
        mulsd   %xmm3, %xmm7            # ps*qs
        movsd   32(%rax), %xmm13
        mulsd   8(%rax), %xmm13         # pK*uK
        subsd   %xmm13, %xmm7
        divsd   %xmm12, %xmm7
        addsd   %xmm7, %xmm6            # Us4

        subsd   0(%r10), %xmm1
        mulsd   %xmm8, %xmm1
        addsd   40(%r10), %xmm1
        movsd   %xmm1, 0(%r9)
        subsd   8(%r10), %xmm2
        mulsd   %xmm8, %xmm2
        addsd   48(%r10), %xmm2
        movsd   %xmm2, 8(%r9)
        subsd   16(%r10), %xmm4
        mulsd   %xmm8, %xmm4
        addsd   56(%r10), %xmm4
        movsd   %xmm4, 16(%r9)
        subsd   24(%r10), %xmm5
        mulsd   %xmm8, %xmm5
        addsd   64(%r10), %xmm5
        movsd   %xmm5, 24(%r9)
        subsd   32(%r10), %xmm6
        mulsd   %xmm8, %xmm6
        addsd   72(%r10), %xmm6
        movsd   %xmm6, 32(%r9)
        jmp     .Lnext

.LcopyL:
        .irp v,0,8,16,24,32
        movsd   40+\v(%rsp), %xmm1
        movsd   %xmm1, \v(%r9)
        .endr
        jmp     .Lnext

.LcopyR:
        .irp v,0,8,16,24,32
        movsd   120+\v(%rsp), %xmm1
        movsd   %xmm1, \v(%r9)
        .endr
        jmp     .Lnext

.Lzero:
        movsd   %xmm15, 0(%r9)
        movsd   %xmm15, 8(%r9)
        movsd   %xmm15, 16(%r9)
        movsd   %xmm15, 24(%r9)
        movsd   %xmm15, 32(%r9)

.Lnext:
        addq    $56, %rdx
        addq    $56, %rsi
        addq    $8, %rcx
        addq    $40, %r9
        decq    %rdi
        jnz     .Lloop

        addq    $168, %rsp
        ret
        .size spark_riemann, .-spark_riemann
        .section .note.GNU-stack,"",@progbits
