/*
 * void ni_flattening(long n, const double *q, double *flat);
 *
 * q holds n+4 cells, numbered -2 .. n+1, 7 doubles per cell:
 *
 *   q[7*(i+2) + 0] = density
 *   q[7*(i+2) + 1] = x-velocity    (u)
 *   q[7*(i+2) + 2] = y-velocity
 *   q[7*(i+2) + 3] = z-velocity
 *   q[7*(i+2) + 4] = pressure      (p)
 *   q[7*(i+2) + 5] = gamma
 *   q[7*(i+2) + 6] = internal energy
 *
 * Byte offsets of the values needed here, relative to a pointer
 * R = &q[7*(i+2)]  (first double of cell i):
 *
 *   p[i-2] : -80        p[i-1] : -24       u[i]   :   8
 *   p[i]   :  32        gamma[i]: 40       u[i+1] :  64
 *   p[i+1] :  88        p[i+2] : 144
 *
 * Per cell:
 *   Delta = |p[i+1] - p[i-1]|
 *   b     = Delta / max(1e-99, |p[i+2] - p[i-2]|)
 *   Z     = Delta / (gamma[i]*p[i])
 *   a     = max(0, min(1, (0.85 - b) / (0.85 - 0.75)))
 *   f     = max(a, min(1, (0.75 - Z) / (0.75 - 0.25)))  if u[i+1] < u[i]
 *   f     = 1                                            otherwise
 *   flat[i] = f
 *
 * SSE2 only, no callee-saved registers touched, no stack usage.
 */

    .section .rodata
    .p2align 4
.LC_abs:                            /* sign-bit clearing mask */
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_eta:
    .double 1e-99
.LC_085:
    .double 0.85
.LC_075:
    .double 0.75
.LC_025:
    .double 0.25
.LC_one:
    .double 1.0
.LC_zero:
    .double 0.0

    .text
    .p2align 4,,15
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi              /* n <= 0: nothing to do */
    jle     .Ldone

    /* ---- loop invariant constants ---- */
    movsd   .LC_085(%rip), %xmm12   /* 0.85          */
    movsd   .LC_075(%rip), %xmm13   /* 0.75          */
    movsd   .LC_one(%rip), %xmm10   /* 1.0           */
    movsd   .LC_zero(%rip), %xmm11  /* 0.0           */
    movsd   .LC_eta(%rip), %xmm14   /* eta = 1e-99   */
    movapd  .LC_abs(%rip), %xmm15   /* |x| mask      */
    movaps  %xmm12, %xmm8
    subsd   %xmm13, %xmm8           /* 0.85 - 0.75   */
    movaps  %xmm13, %xmm9
    subsd   .LC_025(%rip), %xmm9    /* 0.75 - 0.25   */

    /*
     * rdi = remaining cell count
     * rsi = &q[7*(i+2)]  (base of cell i's block of 7 doubles)
     * rdx = &flat[i]
     */
    leaq    112(%rsi), %rsi

    .p2align 4
.Lloop:
    /* Delta = |p[i+1] - p[i-1]| */
    movsd   88(%rsi), %xmm0         /* p[i+1] */
    subsd  -24(%rsi), %xmm0         /* p[i+1] - p[i-1] */
    andpd   %xmm15, %xmm0           /* Delta */

    /* b = Delta / max(eta, |p[i+2] - p[i-2]|) */
    movsd   144(%rsi), %xmm1        /* p[i+2] */
    subsd  -80(%rsi), %xmm1         /* p[i+2] - p[i-2] */
    andpd   %xmm15, %xmm1
    maxsd   %xmm14, %xmm1           /* max(eta, |.|) */
    movaps  %xmm0, %xmm2
    divsd   %xmm1, %xmm2            /* xmm2 = b */

    /* Z = Delta / (gamma[i] * p[i]) */
    movsd   40(%rsi), %xmm1         /* gamma[i] */
    mulsd   32(%rsi), %xmm1         /* gamma[i]*p[i] */
    divsd   %xmm1, %xmm0            /* xmm0 = Z */

    /* a = max(0, min(1, (0.85 - b) / (0.85 - 0.75))) */
    movaps  %xmm12, %xmm1           /* 0.85 */
    subsd   %xmm2, %xmm1            /* 0.85 - b */
    divsd   %xmm8, %xmm1            /* / (0.85 - 0.75) */
    minsd   %xmm10, %xmm1           /* min(1, .) */
    maxsd   %xmm11, %xmm1           /* max(0, .) -> a */

    /* h = max(a, min(1, (0.75 - Z) / (0.75 - 0.25))) */
    movaps  %xmm13, %xmm2           /* 0.75 */
    subsd   %xmm0, %xmm2            /* 0.75 - Z */
    divsd   %xmm9, %xmm2            /* / (0.75 - 0.25) */
    minsd   %xmm10, %xmm2           /* min(1, .) */
    maxsd   %xmm1, %xmm2            /* max(a, .) -> h */

    /* f = (u[i+1] < u[i]) ? h : 1.0   (NaN-safe: false -> 1.0) */
    movsd   64(%rsi), %xmm3         /* u[i+1] */
    cmpsd   $1, 8(%rsi), %xmm3      /* mask = (u[i+1] < u[i]) ? ~0 : 0 */
    andpd   %xmm3, %xmm2            /* h or 0 */
    andnpd  %xmm10, %xmm3           /* 1.0 or 0 */
    orpd    %xmm3, %xmm2            /* f */

    movsd   %xmm2, (%rdx)           /* flat[i] = f */

    addq    $56, %rsi               /* next cell block */
    addq    $8, %rdx                /* next flat element */
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret

    .size   ni_flattening, .-ni_flattening
