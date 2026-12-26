        .text
        .globl  ni_flattening
        .type   ni_flattening, @function

/* void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * Cell i base offset in q (bytes): 56*(i+2)
 *   DENS 0, VELX 8, VELY 16, VELZ 24, PRES 32, GAMC 40, RHOE 48
 */

ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        /* rsi -> &Q(0,0) = q + 56*2 */
        addq    $112, %rsi

        /* constants */
        movsd   .LC_absmask(%rip), %xmm8    /* 0x7fffffffffffffff */
        movsd   .LC_tiny(%rip), %xmm9       /* 1e-99 */
        movsd   .LC_one(%rip), %xmm10       /* 1.0 */
        movsd   .LC_a0(%rip), %xmm11        /* 0.85 */
        movsd   .LC_a1(%rip), %xmm12        /* 1/0.10 = 10.0 */
        movsd   .LC_f0(%rip), %xmm13        /* 0.75 */
        movsd   .LC_f1(%rip), %xmm14        /* 1/0.50 = 2.0 */

        xorq    %rcx, %rcx
.Lloop:
        /* dp = |P(i+1) - P(i-1)| */
        movsd   88(%rsi), %xmm0             /* P(i+1): 56*1+32 = 88 */
        subsd   -24(%rsi), %xmm0            /* P(i-1): -56+32 = -24 */
        andpd   %xmm8, %xmm0                /* dp */

        /* dp2 = |P(i+2) - P(i-2)| */
        movsd   144(%rsi), %xmm1            /* P(i+2): 112+32 = 144 */
        subsd   -80(%rsi), %xmm1            /* P(i-2): -112+32 = -80 */
        andpd   %xmm8, %xmm1                /* dp2 */

        /* denom = max(dp2, 1e-99) */
        maxsd   %xmm9, %xmm1

        /* b = dp / denom */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                /* b */

        /* z = dp / (GAMC(i) * PRES(i)) */
        movsd   40(%rsi), %xmm3             /* gamc */
        mulsd   32(%rsi), %xmm3             /* gamc*pres */
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4                /* z */

        /* a = clamp((0.85 - b)*10, 0, 1) */
        movapd  %xmm11, %xmm5
        subsd   %xmm2, %xmm5
        mulsd   %xmm12, %xmm5
        minsd   %xmm10, %xmm5               /* min(a,1.0) */
        xorpd   %xmm6, %xmm6
        maxsd   %xmm6, %xmm5                /* max(a,0.0)  -> a */

        /* f = 1.0 */
        movapd  %xmm10, %xmm7

        /* if (VELX(i+1) < VELX(i)) */
        movsd   64(%rsi), %xmm1             /* VELX(i+1): 56+8 = 64 */
        comisd  8(%rsi), %xmm1              /* compare with VELX(i) */
        jae     .Lstore

        /* fz = min((0.75 - z)*2, 1.0); f = max(a, fz) */
        movapd  %xmm13, %xmm7
        subsd   %xmm4, %xmm7
        mulsd   %xmm14, %xmm7
        minsd   %xmm10, %xmm7
        maxsd   %xmm5, %xmm7

.Lstore:
        minsd   %xmm10, %xmm7               /* f = min(f, 1.0) */
        movsd   %xmm7, (%rdx,%rcx,8)

        addq    $56, %rsi
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align  8
.LC_absmask:
        .quad   0x7fffffffffffffff
.LC_tiny:
        .double 1e-99
.LC_one:
        .double 1.0
.LC_a0:
        .double 0.85
.LC_a1:
        .double 10.0
.LC_f0:
        .double 0.75
.LC_f1:
        .double 2.0
