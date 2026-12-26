/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 * System V AMD64 ABI:   rdi = n,  rsi = q,  xmm0 = tiny,  rdx = shock
 *
 * q holds n+2 cells (indices -1 .. n), 7 doubles per cell,
 * cell j starts at byte offset 56*(j+1):
 *      +0  rho, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 e
 *
 * Per iteration we keep a sliding window over the three cells
 * i-1, i, i+1 in XMM registers:
 *      xmm2=c[i-1] xmm3=c[i] xmm4=c[i+1]
 *      xmm5=p[i-1] xmm6=p[i] xmm7=p[i+1]
 *      xmm8=u[i-1] xmm9=u[i] xmm10=u[i+1]
 *      xmm0 = tiny, xmm11 = 0.5, xmm12 = 0.1, xmm15 = sign-bit mask
 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
        .p2align 4
spark_shockdetect:
        .cfi_startproc

        testq   %rdi, %rdi
        jle     .Ldone

        /* ---- constants ---- */
        movsd   .LC_half(%rip), %xmm11          /* xmm11 = 0.5          */
        movsd   .LC_tenth(%rip), %xmm12         /* xmm12 = 0.1          */
        pcmpeqd %xmm15, %xmm15
        psllq   $63, %xmm15                     /* xmm15 = 0x8000..00   */

        /* ================= cell i = -1 : base q + 0 ================= */
        movsd   40(%rsi), %xmm14                /* gamma[-1]            */
        movsd   32(%rsi), %xmm5                 /* p[-1]                */
        movsd   0(%rsi), %xmm13                 /* rho[-1]              */
        maxsd   %xmm0, %xmm13                   /* max(rho, tiny)       */
        mulsd   %xmm5, %xmm14                   /* gamma*p              */
        divsd   %xmm13, %xmm14                  /* (gamma*p)/max        */
        sqrtsd  %xmm14, %xmm2                   /* c[-1]                */
        movsd   8(%rsi), %xmm8                  /* u[-1]                */

        /* ================= cell i =  0 : base q + 56 ================ */
        movsd   96(%rsi), %xmm14                /* gamma[0]             */
        movsd   88(%rsi), %xmm6                 /* p[0]                 */
        movsd   56(%rsi), %xmm13                /* rho[0]               */
        maxsd   %xmm0, %xmm13                   /* max(rho, tiny)       */
        mulsd   %xmm6, %xmm14                   /* gamma*p              */
        divsd   %xmm13, %xmm14
        sqrtsd  %xmm14, %xmm3                   /* c[0]                 */
        movsd   64(%rsi), %xmm9                 /* u[0]                 */

        leaq    112(%rsi), %r8                  /* &cell 1 = q+56*2     */
        movq    %rdi, %rcx                      /* iteration counter    */

        .p2align 4
.Lloop:
        /* --------- load cell i+1 (base %r8) and compute c[i+1] ------ */
        movsd   0(%r8), %xmm13                  /* rho[i+1]             */
        movsd   32(%r8), %xmm7                  /* p[i+1]               */
        movsd   40(%r8), %xmm14                 /* gamma[i+1]           */
        movsd   8(%r8), %xmm10                  /* u[i+1]               */
        maxsd   %xmm0, %xmm13                   /* max(rho[i+1], tiny)  */
        mulsd   %xmm7, %xmm14                   /* gamma[i+1]*p[i+1]    */
        divsd   %xmm13, %xmm14
        sqrtsd  %xmm14, %xmm4                   /* c[i+1]               */
        addq    $56, %r8                        /* next cell            */

        /* --------- div = 0.5*(u[i+1] - u[i-1]) --------------------- */
        movapd  %xmm10, %xmm1
        subsd   %xmm8, %xmm1                    /* u[i+1] - u[i-1]      */
        mulsd   %xmm11, %xmm1                   /* div                  */

        /* --------- grad = |0.5 * (p[i+1] - p[i-1])| ---------------- */
        movapd  %xmm7, %xmm13
        subsd   %xmm5, %xmm13
        mulsd   %xmm11, %xmm13
        andpd   %xmm15, %xmm13                  /* grad                 */

        /* --------- pmin = min(p[i-1],p[i],p[i+1]); cond 1 ----------- */
        movapd  %xmm5, %xmm14                   /* p[i-1]               */
        minsd   %xmm6, %xmm14                   /* min with p[i]        */
        minsd   %xmm7, %xmm14                   /* pmin                 */
        mulsd   %xmm11, %xmm14                  /* 0.5*pmin             */

        ucomisd %xmm14, %xmm13                  /* grad ? 0.5*pmin      */
        setae   %al                             /* grad >= 0.5*pmin     */

        /* --------- cmin = min(c[i-1],c[i],c[i+1]); cond 2 ---------- */
        movapd  %xmm2, %xmm14                   /* c[i-1]               */
        minsd   %xmm3, %xmm14                   /* min with c[i]        */
        minsd   %xmm4, %xmm14                   /* cmin                 */
        mulsd   %xmm12, %xmm14                  /* 0.1*cmin             */
        xorpd   %xmm15, %xmm14                  /* -(0.1*cmin)          */
        ucomisd %xmm1, %xmm14                   /* -(0.1*cmin) ? div    */
        setae   %r9b                            /* <= div               */

        andb    %r9b, %al
        movzbq  %al, %rax
        movq    %rax, (%rdx)                    /* shock[i] = 0 or 1    */
        addq    $8, %rdx

        /* --------- slide window: (i-1,i,i+1) -> (i,i+1,i+2) -------- */
        movapd  %xmm3, %xmm2                    /* c[i-1] <- c[i]       */
        movapd  %xmm4, %xmm3                    /* c[i]   <- c[i+1]     */
        movapd  %xmm6, %xmm5                    /* p[i-1] <- p[i]       */
        movapd  %xmm7, %xmm6                    /* p[i]   <- p[i+1]     */
        movapd  %xmm9, %xmm8                    /* u[i-1] <- u[i]       */
        movapd  %xmm10, %xmm9                   /* u[i]   <- u[i+1]     */

        decq    %rcx
        jnz     .Lloop

.Ldone:
        ret
        .cfi_endproc
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .align 8
.LC_half:
        .double 0.5
.LC_tenth:
        .double 0.1

        .section .note.GNU-stack,"",@progbits
