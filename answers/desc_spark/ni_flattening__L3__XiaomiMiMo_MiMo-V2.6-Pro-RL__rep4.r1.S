/*
 *  void ni_flattening(long n, const double *q, double *flat);
 *
 *  q : states of the n+4 cells numbered -2 .. n+1, 7 doubles / cell:
 *      0 density, 1 x-velocity, 2 y-velocity, 3 z-velocity,
 *      4 pressure, 5 gamma, 6 internal energy per unit volume;
 *      value v of cell i is q[7*(i+2)+v].
 *  flat : n output doubles, flat[i] for cell i.
 *
 *  For cell i (0 <= i < n) use the byte base
 *      R = q + 56*i + 32        ( = &q[7*i + 4] ),   then
 *      p(i-2)  = [R +   0]      q[7*i +  4]
 *      p(i-1)  = [R +  56]      q[7*i + 11]
 *      p(i)    = [R + 112]      q[7*i + 18]
 *      p(i+1)  = [R + 168]      q[7*i + 25]
 *      p(i+2)  = [R + 224]      q[7*i + 32]
 *      gamma_i = [R + 120]      q[7*i + 19]
 *      vx_i    = [R +  88]      q[7*i + 15]
 *      vx(i+1) = [R + 144]      q[7*i + 22]
 *
 *  d = |p(i+1) - p(i-1)|
 *  b = d / max(|p(i+2) - p(i-2)|, 1e-99)
 *  z = d / (gamma_i * p(i))
 *
 *  A = clamp((0.85 - b) / 0.10, 0, 1)
 *  B = min((0.75 - z) / 0.50, 1)
 *  v = min(1, max(A, B))
 *  flat[i] = (vx(i+1) < vx_i) ? v : 1.0
 *
 *  SysV AMD64: rdi = n, rsi = q, rdx = flat.  SSE2 only, no calls.
 */

        .text
        .p2align 4
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi              /* n <= 0 -> nothing to do       */
        jle     .Ldone
        movq    %rdi, %rcx              /* loop counter                  */
        leaq    32(%rsi), %rsi          /* R = &q[7*i+4] for i = 0       */

        .p2align 4
.Lloop:
        /* ------------------- d = |p(i+1) - p(i-1)| ----------------- */
        movsd   56(%rsi), %xmm0         /* p(i-1)                        */
        movsd   168(%rsi), %xmm1        /* p(i+1)                        */
        subsd   %xmm0, %xmm1
        andpd   .Labs(%rip), %xmm1      /* d                             */

        /* ------------------- denominator of b ---------------------- */
        movsd   0(%rsi), %xmm2          /* p(i-2)                        */
        movsd   224(%rsi), %xmm3        /* p(i+2)                        */
        subsd   %xmm2, %xmm3
        andpd   .Labs(%rip), %xmm3
        maxsd   .Ltiny(%rip), %xmm3     /* max(|p(i+2)-p(i-2)|, 1e-99) */

        /* ------------------- b and z -------------------------------- */
        movapd  %xmm1, %xmm4
        divsd   %xmm3, %xmm4            /* b                             */

        movsd   112(%rsi), %xmm5        /* p(i)                          */
        mulsd   120(%rsi), %xmm5        /* gamma_i * p(i)                */
        divsd   %xmm5, %xmm1            /* z                             */

        /* ------------------- A = clamp((0.85-b)/0.10, 0, 1) -------- */
        movsd   .Lc085(%rip), %xmm6
        subsd   %xmm4, %xmm6            /* 0.85 - b                      */
        divsd   .Lc010(%rip), %xmm6     /* (0.85 - b)/0.10               */
        maxsd   .Lzero(%rip), %xmm6     /* >= 0                          */
        minsd   .Lone(%rip), %xmm6      /* <= 1                          */

        /* ------------------- B = min((0.75-z)/0.50, 1) ------------- */
        movsd   .Lc075(%rip), %xmm7
        subsd   %xmm1, %xmm7            /* 0.75 - z                      */
        divsd   .Lc050(%rip), %xmm7     /* (0.75 - z)/0.50               */
        minsd   .Lone(%rip), %xmm7      /* capped at 1                   */

        /* ------------------- v = min(1, max(A, B)) ----------------- */
        maxsd   %xmm7, %xmm6            /* max(A, B)                     */
        minsd   .Lone(%rip), %xmm6      /* finally capped at 1           */

        /* ------------- select: vx(i+1) < vx_i ? v : 1.0 ----------- */
        movsd   88(%rsi), %xmm8         /* vx_i                          */
        movsd   144(%rsi), %xmm9        /* vx(i+1)                       */
        cmpltsd %xmm8, %xmm9            /* mask = (vx(i+1) < vx_i)       */
        movapd  %xmm9, %xmm8            /* keep mask                     */
        andpd   %xmm9, %xmm6            /* v   &  mask                   */
        andnpd  .Lones(%rip), %xmm8     /* 1.0 & ~mask                   */
        orpd    %xmm8, %xmm6            /* result                        */

        movsd   %xmm6, (%rdx)           /* flat[i]                       */

        addq    $56, %rsi               /* next cell: +7 doubles         */
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align 16
.Labs:                                  /* mask clearing the sign bit    */
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align 16
.Lones:                                 /* 1.0, 1.0 (128-bit operand)    */
        .double 1.0
        .double 1.0
        .align 8
.Lone:
        .double 1.0
.Lzero:
        .double 0.0
.Ltiny:
        .double 1.0e-99
.Lc085:
        .double 0.85
.Lc010:
        .double 0.10
.Lc075:
        .double 0.75
.Lc050:
        .double 0.50

        .section .note.GNU-stack,"",@progbits
