/*
 * void ni_flattening(long n, const double *q, double *flat);
 *
 * System V AMD64:  n -> %rdi,  q -> %rsi,  flat -> %rdx
 *
 * q holds n+4 cells, numbered -2 .. n+1, 7 doubles per cell stored
 * consecutively:
 *      density, x-velocity, y-velocity, z-velocity,
 *      pressure, gamma, internal-energy
 * The value v of cell j lives at q[7*(j+2)+v].
 *
 * offsets of the quantities needed for cell i, measured from p_i
 * (q[7i+18], i.e. byte offset 144+56*i):
 *      p_{i-2} :  7i+ 4   -> -112
 *      p_{i-1} :  7i+11   ->  -56
 *      u_i     :  7i+15   ->  -24
 *      p_i     :  7i+18   ->    0
 *      gamma_i :  7i+19   ->   +8
 *      u_{i+1} :  7i+22   ->  +32
 *      p_{i+1} :  7i+25   ->  +56
 *      p_{i+2} :  7i+32   -> +112
 *
 * flat[i] is written with the flattening coefficient of cell i
 * (0 <= i < n).  q and flat never overlap, n >= 1.
 *
 * Only SSE2 is used (no calls, no AVX-512).
 */

        .text
        .p2align 4
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi                 /* n >= 1 in the contract, be safe */
        jle     .Ldone

        /* ---- constants kept in registers for the whole loop ---- */
        movsd   .Labsmask(%rip), %xmm8     /* 0x7fffffffffffffff */
        movsd   .Leta(%rip), %xmm9         /* 1e-99 */
        movsd   .Lp85(%rip), %xmm10        /* 0.85 */
        movsd   .Lp75(%rip), %xmm15        /* 0.75 */
        movapd  %xmm10, %xmm11
        subsd   %xmm15, %xmm11             /* 0.85 - 0.75 (exact) */
        movsd   .Lone(%rip), %xmm12        /* 1.0 */
        xorpd   %xmm13, %xmm13             /* +0.0 */
        pcmpeqw %xmm14, %xmm14             /* all ones */

        leaq    144(%rsi), %r8             /* &p_0 = q[18] */
        movq    %rdx, %r9                  /* &flat[0] */

        .p2align 4
.Lloop:
        /* the five pressures, gamma_i and the two velocities */
        movsd   -112(%r8), %xmm0           /* p_{i-2} */
        movsd    -56(%r8), %xmm1           /* p_{i-1} */
        movsd      0(%r8), %xmm2           /* p_i */
        movsd      8(%r8), %xmm3           /* gamma_i */
        movsd     56(%r8), %xmm4           /* p_{i+1} */
        movsd    112(%r8), %xmm5           /* p_{i+2} */

        /* dp = |p_{i+1} - p_{i-1}| */
        movapd  %xmm4, %xmm6
        subsd   %xmm1, %xmm6
        andpd   %xmm8, %xmm6

        /* den = max(eta, |p_{i+2} - p_{i-2}|) */
        movapd  %xmm5, %xmm7
        subsd   %xmm0, %xmm7
        andpd   %xmm8, %xmm7
        maxsd   %xmm9, %xmm7

        /* b = dp / den */
        movapd  %xmm6, %xmm0
        divsd   %xmm7, %xmm0

        /* a = max(0, min(1, (0.85 - b)/(0.85 - 0.75))) */
        movapd  %xmm10, %xmm1
        subsd   %xmm0, %xmm1
        divsd   %xmm11, %xmm1
        minsd   %xmm12, %xmm1
        maxsd   %xmm13, %xmm1

        /* Z = dp / (gamma_i * p_i) */
        mulsd   %xmm2, %xmm3
        divsd   %xmm3, %xmm6

        /* t = min(1, (0.75 - Z)/(0.75 - 0.25)) = min(1, 2*(0.75 - Z)) */
        movapd  %xmm15, %xmm7
        subsd   %xmm6, %xmm7
        addsd   %xmm7, %xmm7               /* *2 and the division by 0.5 agree */
        minsd   %xmm12, %xmm7
        maxsd   %xmm1, %xmm7               /* f2 = max(a, t)  in [0,1] */

        /* mask = (u_{i+1} < u_i), strictly, false for unordered */
        movsd   -24(%r8), %xmm1            /* u_i */
        movsd    32(%r8), %xmm2            /* u_{i+1} */
        comisd  %xmm1, %xmm2
        setb    %r10b                      /* CF = 1  -> below or unordered */
        setnp   %r11b                      /* PF = 0  -> ordered */
        andb    %r11b, %r10b
        movzbl  %r10b, %r10d
        negq    %r10                       /* 0x0000000000000000 / all ones */
        movq    %r10, %xmm0                /* mask */

        /* f = mask ? f2 : 1.0 */
        movapd  %xmm7, %xmm2               /* f2 */
        andpd   %xmm0, %xmm2               /* f2 & mask */
        movapd  %xmm14, %xmm1              /* all ones */
        xorpd   %xmm0, %xmm1               /* ~mask */
        andpd   %xmm12, %xmm1              /* 1.0 & ~mask */
        orpd    %xmm1, %xmm2
        movsd   %xmm2, (%r9)

        addq    $56, %r8                   /* next p_i */
        addq    $8, %r9                    /* next flat[i] */
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align 8
.Labsmask:
        .quad   0x7fffffffffffffff
.Leta:
        .double 1e-99
.Lp85:
        .quad   0x3feb333333333333         /* double(0.85) */
.Lp75:
        .quad   0x3fe8000000000000         /* double(0.75) */
.Lone:
        .quad   0x3ff0000000000000         /* 1.0 */
