/*
 *  void ni_flattening(long n, const double *q, double *flat);
 *
 *  System V AMD64: rdi = n, rsi = q, rdx = flat
 *
 *  Memory layout of q (7 doubles per cell, cell stride = 56 bytes):
 *      cell i (i = -2 .. n+1) lives at q[7*(i+2) + v],  v = 0..6:
 *          v = 0  density
 *          v = 1  x-velocity          (u)
 *          v = 2  y-velocity
 *          v = 3  z-velocity
 *          v = 4  pressure            (p)
 *          v = 5  adiabatic index     (gamma)
 *          v = 6  internal energy
 *
 *      byte offset of value v of cell i = 8*(7*(i+2)+v) = 56*i + 8*(14+v):
 *          u(i)        = 56*i + 120
 *          p(i)        = 56*i + 144
 *          gamma(i)    = 56*i + 152
 *
 *  For 0 <= i < n:
 *      dp = |p(i+1) - p(i-1)|
 *      b  = dp / max(eta, |p(i+2) - p(i-2)|),   eta = 1e-99
 *      Z  = dp / (gamma(i) * p(i))
 *      a  = max(0, min(1, (0.85 - b) / (0.85 - 0.75)))
 *      c  = min(1, (0.75 - Z) / (0.75 - 0.25))
 *      f  = max(a, c)   if u(i+1) < u(i)     else f = 1
 *      flat[i] = f
 *
 *  Because a >= 0 and min(1, .) <= 1, we have 0 <= x = max(a,c) <= 1, so
 *      f = max(x, sel),  with sel = 0.0 when u(i+1) < u(i), else sel = 1.0.
 *  The select is done with an integer -> double conversion (exact 0.0/1.0)
 *  and one maxsd, which avoids floating point masks / NaN behaviour.
 *
 *  SSE2 scalar FP only; no calls to anything.
 */

        .text
        .p2align 4
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        /* pointers for the current cell i */
        leaq    120(%rsi), %r8              /* &u(i)      */
        leaq    144(%rsi), %r9              /* &p(i)      */
        leaq    152(%rsi), %r10             /* &gamma(i)  */

        /* constants */
        pxor    %xmm14, %xmm14              /* 0.0                      */
        movsd   .LC_one(%rip), %xmm8        /* 1.0                      */
        movsd   .LC_085(%rip), %xmm9        /* 0.85                     */
        movsd   .LC_075(%rip), %xmm10       /* 0.75                     */
        movapd  %xmm9, %xmm11
        subsd   %xmm10, %xmm11              /* 0.85 - 0.75 (in double)  */
        movsd   .LC_half(%rip), %xmm12      /* 0.75 - 0.25 = 0.5        */
        movsd   .LC_eta(%rip), %xmm13       /* eta = 1e-99              */

.Lloop:
        /* dp = |p(i+1) - p(i-1)| */
        movsd   56(%r9), %xmm0
        subsd   -56(%r9), %xmm0
        andpd   .LC_abs(%rip), %xmm0        /* xmm0 = dp > 0            */

        /* b = dp / max(eta, |p(i+2) - p(i-2)|) */
        movsd   112(%r9), %xmm1
        subsd   -112(%r9), %xmm1
        andpd   .LC_abs(%rip), %xmm1        /* |p(i+2)-p(i-2)|          */
        maxsd   %xmm13, %xmm1               /* max(eta, |.|)            */
        movapd  %xmm0, %xmm2
        divsd   %xmm1, %xmm2                /* xmm2 = b                 */

        /* Z = dp / (gamma(i) * p(i)) */
        movsd   (%r9), %xmm3                /* p(i)                     */
        mulsd   (%r10), %xmm3               /* p(i) * gamma(i)          */
        movapd  %xmm0, %xmm4
        divsd   %xmm3, %xmm4                /* xmm4 = Z                 */

        /* a = max(0, min(1, (0.85 - b) / (0.85 - 0.75))) */
        movapd  %xmm9, %xmm5
        subsd   %xmm2, %xmm5                /* 0.85 - b                 */
        divsd   %xmm11, %xmm5
        minsd   %xmm8, %xmm5                /* min(1, .)                */
        maxsd   %xmm14, %xmm5               /* a in [0,1]               */

        /* x = max(a, min(1, (0.75 - Z) / (0.75 - 0.25))) */
        movapd  %xmm10, %xmm6
        subsd   %xmm4, %xmm6                /* 0.75 - Z                 */
        divsd   %xmm12, %xmm6
        minsd   %xmm8, %xmm6                /* c = min(1, .)            */
        maxsd   %xmm5, %xmm6                /* xmm6 = x in [0,1]        */

        /* sel = 0.0 if u(i+1) < u(i) else 1.0 ;  f = max(x, sel) */
        movsd   (%r8), %xmm7                /* u(i)                     */
        movsd   56(%r8), %xmm15             /* u(i+1)                   */
        /* compare u(i+1) (dst) with u(i) (src): CF = 1 iff u(i+1) < u(i) */
        ucomisd %xmm7, %xmm15
        setb    %al                         /* 1 iff u(i+1) < u(i)      */
        movzbl  %al, %eax
        xorl    $1, %eax                    /* 1 iff u(i+1) >= u(i)     */
        cvtsi2sdl %eax, %xmm7               /* exactly 0.0 or 1.0       */
        maxsd   %xmm7, %xmm6                /* f = max(x, sel)          */

        movsd   %xmm6, (%rdx)               /* flat[i] = f              */

        /* advance to cell i+1 */
        addq    $56, %r8
        addq    $56, %r9
        addq    $56, %r10
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .p2align 4
.LC_abs:
        .quad   0x7fffffffffffffff
        .quad   0x0000000000000000
.LC_one:
        .double 1.0
.LC_085:
        .double 0.85
.LC_075:
        .double 0.75
.LC_half:
        .double 0.5
.LC_eta:
        .double 1.0e-99

        .section .note.GNU-stack,"",@progbits
