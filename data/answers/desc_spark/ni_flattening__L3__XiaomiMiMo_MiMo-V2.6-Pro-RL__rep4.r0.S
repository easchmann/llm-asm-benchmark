/*
 *  ni_flattening(long n, const double *q, double *flat)
 *
 *  q : the states of the n+4 cells numbered -2 .. n+1, 7 doubles / cell
 *      0 density, 1 x-velocity, 2 y-velocity, 3 z-velocity,
 *      4 pressure, 5 gamma, 6 internal energy per unit volume
 *      value v of cell i is q[7*(i+2)+v]
 *  flat[i] : flattening coefficient of cell i, 0 <= i < n
 *
 *  For cell i (i = 0 .. n-1) define the byte base
 *      R = q + 56*i + 32            (i.e. &q[7*i + 4])
 *  then the values used are
 *      p_{i-2}  = [R +   0]      (q[7*i +  4])
 *      p_{i-1}  = [R +  56]      (q[7*i + 11])
 *      p_i      = [R + 112]      (q[7*i + 18])
 *      p_{i+1}  = [R + 168]      (q[7*i + 25])
 *      p_{i+2}  = [R + 224]      (q[7*i + 32])
 *      gamma_i  = [R + 120]      (q[7*i + 19])
 *      vx_i     = [R +  88]      (q[7*i + 15])
 *      vx_{i+1} = [R + 144]      (q[7*i + 22])
 *
 *  d = |p_{i+1} - p_{i-1}|
 *  b = d / max(|p_{i+2} - p_{i-2}|, 1e-99)
 *  z = d / (gamma_i * p_i)
 *
 *  if (vx_{i+1} < vx_i)
 *      flat[i] = min(1, max( clamp((0.85 - b)/0.10, 0, 1),
 *                               min((0.75 - z)/0.50, 1) ))
 *  else
 *      flat[i] = 1
 *
 *  SysV AMD64: rdi = n, rsi = q, rdx = flat   (xmm are all caller saved)
 *  SSE2 only, no external calls.
 */

        .text
        .p2align 4
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi              /* n <= 0 -> nothing to do     */
        jle     .Ldone
        movq    %rdi, %r8               /* loop counter                */
        leaq    32(%rsi), %rsi          /* R = &q[7*i+4] for i = 0     */

        .p2align 4
.Lloop:
        /* ---------------- d = |p_{i+1} - p_{i-1}| ---------------- */
        movsd   56(%rsi), %xmm2         /* p_{i-1}                     */
        movsd   168(%rsi), %xmm3        /* p_{i+1}                     */
        subsd   %xmm2, %xmm3            /* p_{i+1} - p_{i-1}           */
        andpd   .Labs(%rip), %xmm3      /* d                           */

        /* ---------------- denominator of b --------------------- */
        movsd   0(%rsi), %xmm0          /* p_{i-2}                     */
        movsd   224(%rsi), %xmm1        /* p_{i+2}                     */
        subsd   %xmm0, %xmm1
        andpd   .Labs(%rip), %xmm1      /* |p_{i+2} - p_{i-2}|         */
        maxsd   .Lc1e99(%rip), %xmm1    /* max(., 1e-99)               */

        /* ---------------- b and z ------------------------------ */
        movapd  %xmm3, %xmm4
        divsd   %xmm1, %xmm4            /* b = d/den                   */

        movsd   112(%rsi), %xmm5        /* p_i                         */
        mulsd   120(%rsi), %xmm5        /* gamma_i * p_i               */
        divsd   %xmm5, %xmm3            /* z = d/(gamma_i*p_i)         */

        /* ---------------- A = clamp((0.85-b)/0.10, 0, 1) ------- */
        movsd   .Lc085(%rip), %xmm6
        subsd   %xmm4, %xmm6            /* 0.85 - b                    */
        divsd   .Lc010(%rip), %xmm6     /* (0.85 - b)/0.10             */
        maxsd   .Lzeros(%rip), %xmm6    /* >= 0                        */
        minsd   .Lones(%rip), %xmm6     /* <= 1                        */

        /* ---------------- B = min((0.75-z)/0.50, 1) ----------- */
        movsd   .Lc075(%rip), %xmm7
        subsd   %xmm3, %xmm7            /* 0.75 - z                    */
        divsd   .Lc050(%rip), %xmm7     /* (0.75 - z)/0.50             */
        minsd   .Lones(%rip), %xmm7     /* capped at 1                 */

        /* ---------------- flat[i] = min(1, max(A,B)) ---------- */
        maxsd   %xmm7, %xmm6            /* max(A, B)                   */
        minsd   .Lones(%rip), %xmm6     /* finally capped at 1         */

        /* ---------------- velocity condition ------------------ */
        movsd   144(%rsi), %xmm8        /* vx_{i+1}                    */
        movsd   88(%rsi), %xmm9         /* vx_i                        */
        cmpltsd %xmm9, %xmm8            /* mask = (vx_{i+1} < vx_i)    */

        /* select: condition ? computed : 1.0                     */
        movapd  %xmm6, %xmm10
        andpd   %xmm8, %xmm6            /* computed &  mask            */
        andnpd  .Lones(%rip), %xmm10    /* 1.0       & ~mask           */
        orpd    %xmm10, %xmm6

        movsd   %xmm6, (%rdx)           /* flat[i]                     */

        addq    $56, %rsi               /* next cell: +7 doubles       */
        addq    $8, %rdx
        decq    %r8
        jnz     .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align 16
.Labs:                                  /* clear sign bit (128 bits)   */
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
        .align 16
.Lones:                                 /* 1.0, 1.0  (128-bit operand) */
        .double 1.0
        .double 1.0
        .align 16
.Lzeros:                                /* 0.0, 0.0  (128-bit operand) */
        .double 0.0
        .double 0.0
        .align 8
.Lc085:
        .double 0.85
.Lc010:
        .double 0.10
.Lc075:
        .double 0.75
.Lc050:
        .double 0.50
.Lc1e99:
        .double 1.0e-99

        .section .note.GNU-stack,"",@progbits
