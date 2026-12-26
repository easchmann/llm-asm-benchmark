/* spark_shockdetect: shock detector for a 1-D sweep
 *
 *   void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * Cell layout (7 doubles per cell, cells -1 .. n):
 *   +0  DENS   +8  VELX  +16 VELY  +24 VELZ
 *   +32 PRES   +40 GAMC  +48 RHOE
 * Cell i lives at q + 56*(i+1).
 */

        .section .rodata
        .align 16
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align 8
.Lhalf:
        .double 0.5
.Lmpt1:
        .double -0.1

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Lret

        movapd  .Labsmask(%rip), %xmm15     /* |x| mask            */
        movsd   .Lhalf(%rip), %xmm13        /* 0.5                 */
        movsd   .Lmpt1(%rip), %xmm14        /* -0.1                */

        movq    %rsi, %rcx                  /* rcx -> cell i-1 (i=0 => cell -1) */

/* ---- preload cell -1 : xmm1 = p[-1], xmm2 = c[-1] ---- */
        movsd   32(%rcx), %xmm1             /* pres                */
        movsd   40(%rcx), %xmm7             /* gamc                */
        mulsd   %xmm1, %xmm7                /* gamc*pres           */
        movsd   (%rcx), %xmm8               /* dens                */
        maxsd   %xmm0, %xmm8                /* dens > tiny ? dens : tiny */
        divsd   %xmm8, %xmm7
        sqrtsd  %xmm7, %xmm2

/* ---- preload cell 0 : xmm3 = p[0], xmm4 = c[0] ---- */
        movsd   88(%rcx), %xmm3
        movsd   96(%rcx), %xmm7
        mulsd   %xmm3, %xmm7
        movsd   56(%rcx), %xmm8
        maxsd   %xmm0, %xmm8
        divsd   %xmm8, %xmm7
        sqrtsd  %xmm7, %xmm4

        .align 16
.Lloop:
/* ---- cell i+1 : xmm5 = p[i+1], xmm6 = c[i+1] ---- */
        movsd   144(%rcx), %xmm5            /* pres  (112+32)      */
        movsd   152(%rcx), %xmm7            /* gamc  (112+40)      */
        mulsd   %xmm5, %xmm7
        movsd   112(%rcx), %xmm8            /* dens                */
        maxsd   %xmm0, %xmm8
        divsd   %xmm8, %xmm7
        sqrtsd  %xmm7, %xmm6

/* ---- minp = min(p[i-1], p[i], p[i+1]) ---- */
        movapd  %xmm1, %xmm9
        minsd   %xmm3, %xmm9
        minsd   %xmm5, %xmm9

/* ---- minc = min(c[i-1], c[i], c[i+1]) ---- */
        movapd  %xmm2, %xmm10
        minsd   %xmm4, %xmm10
        minsd   %xmm6, %xmm10

/* ---- gradp = |0.5*(p[i+1] - p[i-1])| ---- */
        movapd  %xmm5, %xmm11
        subsd   %xmm1, %xmm11
        mulsd   %xmm13, %xmm11
        andpd   %xmm15, %xmm11

/* ---- divv = 0.5*(vx[i+1] - vx[i-1]) ---- */
        movsd   120(%rcx), %xmm12           /* velx[i+1] (112+8)   */
        subsd   8(%rcx), %xmm12             /* velx[i-1]           */
        mulsd   %xmm13, %xmm12

/* ---- shock[i] = (gradp >= 0.5*minp) && (-(0.1*minc) >= divv) ---- */
        mulsd   %xmm13, %xmm9               /* 0.5*minp            */
        mulsd   %xmm14, %xmm10              /* -(0.1*minc)         */

        xorl    %eax, %eax
        xorl    %r8d, %r8d
        comisd  %xmm9, %xmm11               /* gradp ? 0.5*minp    */
        setae   %al
        comisd  %xmm12, %xmm10              /* -(0.1*minc) ? divv  */
        setae   %r8b
        andl    %r8d, %eax
        movslq  %eax, %rax
        movq    %rax, (%rdx)

/* ---- slide the window: (i-1,i) <- (i,i+1) ---- */
        movapd  %xmm3, %xmm1
        movapd  %xmm4, %xmm2
        movapd  %xmm5, %xmm3
        movapd  %xmm6, %xmm4

        addq    $56, %rcx
        addq    $8, %rdx
        decq    %rdi
        jne     .Lloop

.Lret:
        ret
        .size   spark_shockdetect, .-spark_shockdetect
        .section .note.GNU-stack,"",@progbits
