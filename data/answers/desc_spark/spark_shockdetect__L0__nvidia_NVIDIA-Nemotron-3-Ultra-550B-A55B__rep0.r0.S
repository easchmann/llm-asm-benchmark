.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* Save callee-saved XMM registers (xmm6-xmm15) */
    subq    $160, %rsp            /* 10 * 16 bytes */
    movdqu  %xmm6, 0(%rsp)
    movdqu  %xmm7, 16(%rsp)
    movdqu  %xmm8, 32(%rsp)
    movdqu  %xmm9, 48(%rsp)
    movdqu  %xmm10, 64(%rsp)
    movdqu  %xmm11, 80(%rsp)
    movdqu  %xmm12, 96(%rsp)
    movdqu  %xmm13, 112(%rsp)
    movdqu  %xmm14, 128(%rsp)
    movdqu  %xmm15, 144(%rsp)

    /* Arguments:
       rdi = n (long)
       rsi = q (const double*)
       xmm0 = tiny (double)
       rdx = shock (long*)
    */
    movq    %rdi, %rbx            /* rbx = n */
    movq    %rsi, %r12            /* r12 = q */
    movq    %rdx, %r13            /* r13 = shock */
    xorq    %r14, %r14            /* r14 = i = 0 */

    /* Load constants into callee-saved XMM registers */
    movsd   %xmm0, %xmm6          /* xmm6 = tiny */
    movq    $0x3fe0000000000000, %rax   /* 0.5 */
    movq    %rax, %xmm7           /* xmm7 = 0.5 */
    movq    $0xbfb999999999999a, %rax   /* -0.1 */
    movq    %rax, %xmm8           /* xmm8 = -0.1 */
    movq    $0x7fefffffffffffff, %rax     /* DBL_MAX */
    movq    %rax, %xmm9           /* xmm9 = DBL_MAX */
    movq    $0x7fffffffffffffff, %rax     /* abs mask */
    movq    %rax, %xmm0           /* xmm0 = abs mask (caller-saved, no need to restore) */

    .p2align 4
.Lloop:
    cmpq    %rbx, %r14
    jge     .Lendloop

    /* Initialize minp = DBL_MAX, minc = DBL_MAX */
    movapd  %xmm9, %xmm1          /* minp */
    movapd  %xmm9, %xmm2          /* minc */

    /* Base address for cell i-1: q + 56*i */
    imulq   $56, %r14, %r15       /* r15 = 56*i */
    addq    %r12, %r15            /* r15 = q + 56*i */

    /* --- Cell i-1 --- */
    movsd   (%r15), %xmm3         /* density */
    movsd   32(%r15), %xmm4       /* pressure */
    movsd   40(%r15), %xmm5       /* gamma */
    minpd   %xmm4, %xmm1          /* minp = min(minp, pressure) */
    maxsd   %xmm6, %xmm3          /* density = max(density, tiny) */
    mulsd   %xmm4, %xmm5          /* gamma * pressure */
    divsd   %xmm3, %xmm5          /* (gamma*pressure)/max(density, tiny) */
    sqrtsd  %xmm5, %xmm5          /* sound speed */
    minpd   %xmm5, %xmm2          /* minc = min(minc, sound) */

    /* --- Cell i --- */
    addq    $56, %r15             /* r15 = q + 56*(i+1) */
    movsd   (%r15), %xmm3         /* density */
    movsd   32(%r15), %xmm4       /* pressure */
    movsd   40(%r15), %xmm5       /* gamma */
    minpd   %xmm4, %xmm1
    maxsd   %xmm6, %xmm3
    mulsd   %xmm4, %xmm5
    divsd   %xmm3, %xmm5
    sqrtsd  %xmm5, %xmm5
    minpd   %xmm5, %xmm2

    /* --- Cell i+1 --- */
    addq    $56, %r15             /* r15 = q + 56*(i+2) */
    movsd   (%r15), %xmm3         /* density */
    movsd   32(%r15), %xmm4       /* pressure */
    movsd   40(%r15), %xmm5       /* gamma */
    minpd   %xmm4, %xmm1
    maxsd   %xmm6, %xmm3
    mulsd   %xmm4, %xmm5
    divsd   %xmm3, %xmm5
    sqrtsd  %xmm5, %xmm5
    minpd   %xmm5, %xmm2

    /* Now r15 points to cell i+1. We need cell i-1 and i+1 for velx and pres.
       Cell i-1 is at r15 - 112, cell i+1 is at r15. */
    subq    $112, %r15            /* r15 = q + 56*i (cell i-1) */

    /* Load velx and pres for i-1 and i+1 */
    movsd   8(%r15), %xmm12       /* velx[i-1] */
    movsd   120(%r15), %xmm13     /* velx[i+1] (offset 56*2+8 = 120) */
    movsd   32(%r15), %xmm14      /* pres[i-1] */
    movsd   144(%r15), %xmm15     /* pres[i+1] (offset 56*2+32 = 144) */

    /* divv = 0.5 * (velx[i+1] - velx[i-1]) */
    subsd   %xmm12, %xmm13        /* xmm13 = velx[i+1] - velx[i-1] */
    mulsd   %xmm7, %xmm13         /* xmm13 = divv */

    /* gradp = 0.5 * (pres[i+1] - pres[i-1]) */
    subsd   %xmm14, %xmm15        /* xmm15 = pres[i+1] - pres[i-1] */
    mulsd   %xmm7, %xmm15         /* xmm15 = gradp (signed) */
    /* gradp = fabs(gradp) */
    andpd   %xmm0, %xmm15         /* clear sign bit */

    /* Condition 1: gradp >= 0.5 * minp */
    mulsd   %xmm7, %xmm1          /* xmm1 = 0.5 * minp */
    ucomisd %xmm1, %xmm15
    setae   %al
    movzbl  %al, %eax

    /* Condition 2: -0.1 * minc >= divv */
    mulsd   %xmm8, %xmm2          /* xmm2 = -0.1 * minc */
    ucomisd %xmm13, %xmm2
    setae   %dl
    movzbl  %dl, %edx

    /* Combine conditions */
    andl    %edx, %eax

    /* Store result to shock[i] */
    movq    %rax, (%r13, %r14, 8)

    /* Next i */
    incq    %r14
    jmp     .Lloop

.Lendloop:
    /* Restore callee-saved XMM registers */
    movdqu  0(%rsp), %xmm6
    movdqu  16(%rsp), %xmm7
    movdqu  32(%rsp), %xmm8
    movdqu  48(%rsp), %xmm9
    movdqu  64(%rsp), %xmm10
    movdqu  80(%rsp), %xmm11
    movdqu  96(%rsp), %xmm12
    movdqu  112(%rsp), %xmm13
    movdqu  128(%rsp), %xmm14
    movdqu  144(%rsp), %xmm15
    addq    $160, %rsp

    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size spark_shockdetect, .-spark_shockdetect
