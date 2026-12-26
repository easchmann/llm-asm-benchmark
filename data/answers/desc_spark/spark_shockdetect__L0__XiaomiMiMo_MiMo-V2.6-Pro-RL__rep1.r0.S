/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 * System V AMD64 ABI:  rdi = n,  rsi = q,  xmm0 = tiny,  rdx = shock
 *
 * q: n+2 cells (indices -1 .. n), 7 consecutive doubles per cell:
 *      DENS +0, VELX +8, VELY +16, VELZ +24, PRES +32, GAMC +40, RHOE +48
 *    cell i starts at byte offset 56*(i+1) from q.
 *
 * For every i we need
 *   minp  = min   p over cells i-1, i, i+1
 *   minc  = min sqrt(gamma*p/max(rho,tiny)) over cells i-1, i, i+1
 *   divv  = 0.5*(Q(i+1,VELX) - Q(i-1,VELX))
 *   gradp = fabs(0.5*(Q(i+1,PRES) - Q(i-1,PRES)))
 *   shock[i] = (gradp >= 0.5*minp) && (-(0.1*minc) >= divv)
 *
 * A sliding window (p and c of cells i-1, i, i+1) is kept in registers, so
 * only one new cell (i+2) has to be evaluated per iteration; the expensive
 * div/sqrt work is then 1/3 of the naive per-iteration cost.
 *
 * Register map
 *   xmm1,xmm2,xmm3 = p of cells i-1, i, i+1
 *   xmm4,xmm5,xmm6 = c of cells i-1, i, i+1
 *   xmm9           = tiny
 *   rcx            = &Q(i, DENS)      rdx = &shock[i]      rdi = n - i
 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
        .p2align 4
spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone

        movapd  %xmm0, %xmm9                /* xmm9 = tiny for the whole loop */
        leaq    56(%rsi), %rcx              /* rcx = &Q(0, DENS) */

        /* ------------- initial window: cells -1, 0, +1 ------------- */
        movsd   -24(%rcx), %xmm1            /* p_{-1} */
        movsd    32(%rcx), %xmm2            /* p_{ 0} */
        movsd    88(%rcx), %xmm3            /* p_{+1} */

        /* c_{-1} */
        movsd   -56(%rcx), %xmm14           /* rho_{-1} */
        maxsd   %xmm9, %xmm14               /* max(rho, tiny) */
        movsd   -16(%rcx), %xmm15           /* gamma_{-1} */
        mulsd   %xmm1, %xmm15               /* gamma * p */
        divsd   %xmm14, %xmm15
        sqrtsd  %xmm15, %xmm4

        /* c_{ 0} */
        movsd     (%rcx), %xmm14            /* rho_{ 0} */
        maxsd   %xmm9, %xmm14
        movsd    40(%rcx), %xmm15           /* gamma_{ 0} */
        mulsd   %xmm2, %xmm15
        divsd   %xmm14, %xmm15
        sqrtsd  %xmm15, %xmm5

        /* c_{+1} */
        movsd    56(%rcx), %xmm14           /* rho_{+1} */
        maxsd   %xmm9, %xmm14
        movsd    96(%rcx), %xmm15           /* gamma_{+1} */
        mulsd   %xmm3, %xmm15
        divsd   %xmm14, %xmm15
        sqrtsd  %xmm15, %xmm6

        .p2align 4
.Lloop:
        /* ---------- minp = min(p_{i-1}, p_i, p_{i+1}) ---------- */
        movapd  %xmm1, %xmm0
        minsd   %xmm2, %xmm0
        minsd   %xmm3, %xmm0

        /* ---------- minc = min(c_{i-1}, c_i, c_{i+1}) ---------- */
        movapd  %xmm4, %xmm7
        minsd   %xmm5, %xmm7
        minsd   %xmm6, %xmm7

        /* ---------- gradp = |0.5*(p_{i+1} - p_{i-1})| ---------- */
        movapd  %xmm3, %xmm15
        subsd   %xmm1, %xmm15
        mulsd   .LC_half(%rip), %xmm15
        andpd   .LC_abs(%rip), %xmm15

        /* ---------- divv = 0.5*(Q(i+1,VELX) - Q(i-1,VELX)) ---------- */
        movsd    64(%rcx), %xmm8            /* v_{i+1} */
        subsd   -48(%rcx), %xmm8            /* - v_{i-1} */
        mulsd   .LC_half(%rip), %xmm8

        /* ---------- shock[i] = (gradp >= 0.5*minp) && (-(0.1*minc) >= divv) ---------- */
        mulsd   .LC_half(%rip), %xmm0       /* 0.5*minp */
        comisd  %xmm0, %xmm15               /* compare gradp with 0.5*minp */
        setae   %al                         /* al = (gradp >= 0.5*minp) */

        mulsd   .LC_tenth(%rip), %xmm7      /* 0.1*minc */
        xorpd   .LC_sign(%rip), %xmm7       /* -(0.1*minc) */
        comisd  %xmm8, %xmm7                /* compare -(0.1*minc) with divv */
        setae   %r8b                        /* r8b = (-(0.1*minc) >= divv) */
        andb    %r8b, %al
        movzbl  %al, %eax
        movq    %rax, (%rdx)                /* shock[i] = 0 or 1 */

        addq    $8, %rdx
        decq    %rdi
        jz      .Ldone

        /* ------- advance: rcx = &Q(i+1,0), evaluate cell i+2 ------- */
        addq    $56, %rcx

        movsd    88(%rcx), %xmm7            /* p_{i+2} */
        movsd    96(%rcx), %xmm15           /* gamma_{i+2} */
        mulsd   %xmm7, %xmm15               /* gamma * p */
        movsd    56(%rcx), %xmm14           /* rho_{i+2} */
        maxsd   %xmm9, %xmm14               /* max(rho, tiny) */
        divsd   %xmm14, %xmm15
        sqrtsd  %xmm15, %xmm15              /* c_{i+2} */

        /* slide the window: (i-1,i,i+1) <- (i,i+1,i+2) */
        movapd  %xmm2, %xmm1
        movapd  %xmm3, %xmm2
        movapd  %xmm7, %xmm3
        movapd  %xmm5, %xmm4
        movapd  %xmm6, %xmm5
        movapd  %xmm15, %xmm6

        jmp     .Lloop

.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .p2align 4
.LC_half:                                       /* 0.5 */
        .quad   0x3FE0000000000000, 0
.LC_tenth:                                      /* 0.1 */
        .quad   0x3FB999999999999A, 0
.LC_abs:                                        /* clear sign bit */
        .quad   0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.LC_sign:                                       /* flip sign bit */
        .quad   0x8000000000000000, 0x0000000000000000

        .section .note.GNU-stack,"",@progbits
