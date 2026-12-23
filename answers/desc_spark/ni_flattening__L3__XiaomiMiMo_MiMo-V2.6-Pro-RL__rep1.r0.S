/*
 *  void ni_flattening(long n, const double *q, double *flat);
 *
 *  System V AMD64 ABI: n = %rdi, q = %rsi, flat = %rdx
 *
 *  Data layout:
 *    cell i (i = -2 .. n+1) occupies q[7*(i+2) .. 7*(i+2)+6] with fields
 *        0: density        1: x-velocity   2: y-velocity   3: z-velocity
 *        4: pressure       5: gamma        6: internal energy density
 *    Consecutive cells are therefore 7 doubles = 56 bytes apart.
 *
 *  For each cell i (0 <= i < n):
 *        d   = |p[i+1] - p[i-1]|
 *        den = max(|p[i+2] - p[i-2]|, 1e-99)
 *        b   = d / den
 *        z   = d / (gamma[i] * p[i])
 *        if (ux[i+1] < ux[i])
 *            A        = clamp((0.85 - b) / 0.10, 0.0, 1.0)
 *            B        = min((0.75 - z) / 0.50, 1.0)
 *            flat[i]  = min(max(A, B), 1.0)
 *        else
 *            flat[i]  = 1.0
 *
 *  The loop walks three pointers through q (pressure, x-velocity, gamma of
 *  the current cell) plus the output pointer.  All registers used are
 *  caller-saved, so no stack frame is needed.
 */

        .text
        .balign 16
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        /* Field base addresses of cell 0 :
         *   cell i, field v -> q + 8*(7*(i+2)+v)
         *   144 = 8*(7*2+4)  pressure
         *   120 = 8*(7*2+1)  x-velocity
         *   152 = 8*(7*2+5)  adiabatic index                        */
        leaq    144(%rsi), %rax          /* &p[0]    */
        leaq    120(%rsi), %rcx          /* &ux[0]   */
        leaq    152(%rsi), %r8           /* &gamma[0] */

        /* xmm15 = |x| mask, xmm14 = 1.0, xmm13 = 1e-99              */
        pcmpeqd %xmm15, %xmm15
        psrlq   $1, %xmm15
        movsd   .LC_one(%rip), %xmm14
        movsd   .LC_tiny(%rip), %xmm13

        .balign 16
.Lloop:
        /* Test the trigger condition ux[i+1] < ux[i].               */
        movsd   56(%rcx), %xmm0          /* ux[i+1]  */
        movsd   (%rcx),   %xmm1          /* ux[i]    */
        comisd  %xmm1, %xmm0             /* ux[i+1] ? ux[i]          */
        jp      .Lcoef1                  /* unordered -> 1.0         */
        jae     .Lcoef1                  /* ux[i+1] >= ux[i] -> 1.0  */

        /* d = |p[i+1] - p[i-1]|                                     */
        movsd   56(%rax), %xmm0          /* p[i+1]                   */
        subsd   -56(%rax), %xmm0         /* p[i+1] - p[i-1]          */
        andpd   %xmm15, %xmm0            /* d                        */

        /* den = max(|p[i+2] - p[i-2]|, 1e-99)                       */
        movsd   112(%rax), %xmm1         /* p[i+2]                   */
        subsd   -112(%rax), %xmm1        /* p[i+2] - p[i-2]          */
        andpd   %xmm15, %xmm1
        maxsd   %xmm13, %xmm1            /* den                      */

        movapd  %xmm0, %xmm2             /* keep d                   */
        divsd   %xmm1, %xmm0             /* b = d / den              */

        movsd   (%r8), %xmm1             /* gamma[i]                 */
        mulsd   (%rax), %xmm1            /* gamma[i] * p[i]          */
        divsd   %xmm1, %xmm2             /* z = d / (gamma*p)        */

        /* A = clamp((0.85 - b) / 0.10, 0.0, 1.0)                    */
        movsd   .LC_85(%rip), %xmm3
        subsd   %xmm0, %xmm3             /* 0.85 - b                 */
        divsd   .LC_10(%rip), %xmm3      /* / 0.10                   */
        xorpd   %xmm0, %xmm0             /* 0.0                      */
        maxsd   %xmm0, %xmm3             /* >= 0                     */
        minsd   %xmm14, %xmm3            /* A <= 1                   */

        /* B = min((0.75 - z) / 0.50, 1.0)                           */
        movsd   .LC_75(%rip), %xmm0
        subsd   %xmm2, %xmm0             /* 0.75 - z                 */
        divsd   .LC_50(%rip), %xmm0      /* / 0.50                   */
        minsd   %xmm14, %xmm0            /* B                        */

        /* flat[i] = min(max(A, B), 1.0)                             */
        maxsd   %xmm0, %xmm3
        minsd   %xmm14, %xmm3
        jmp     .Lstore

.Lcoef1:
        movsd   %xmm14, %xmm3            /* 1.0                      */
.Lstore:
        movsd   %xmm3, (%rdx)

        addq    $56, %rax                /* next cell                */
        addq    $56, %rcx
        addq    $56, %r8
        addq    $8, %rdx                 /* next output slot         */
        decq    %rdi
        jnz     .Lloop
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .balign 8
.LC_one:  .double 1.0
.LC_tiny: .double 1e-99
.LC_85:   .double 0.85
.LC_10:   .double 0.10
.LC_75:   .double 0.75
.LC_50:   .double 0.50

        .section .note.GNU-stack,"",@progbits
