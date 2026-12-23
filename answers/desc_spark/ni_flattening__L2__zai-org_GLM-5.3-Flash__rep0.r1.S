/*
 * ni_flattening(long n, const double *q, double *flat)
 *
 * Computes the flattening coefficient f_i for cells 0..n-1 from the
 * primitive state array q (7 doubles per cell, cells -2..n+1).
 * Field layout per cell: rho, u, v, w, p, gamma, e (indices 0..6).
 * Value v of cell i is q[7*(i+2)+v].
 *
 * For each i, with p = pressure, u = x-velocity, gamma = adiabatic index:
 *   dp    = abs(p_{i+1} - p_{i-1})
 *   b     = dp / max(1e-99, abs(p_{i+2} - p_{i-2}))
 *   Z     = dp / (gamma_i * p_i)
 *   a     = max(0, min(1, (0.85 - b) / (0.85 - 0.75)))
 *   if (u_{i+1} < u_i)  f = max(a, min(1, (0.75 - Z) / (0.75 - 0.25)))
 *   else                f = 1
 *
 * flat[i] = f.
 *
 * GNU assembler, AT&T syntax, System V AMD64.  Uses only SSE2.
 * No external calls.
 */

        .text
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        /* rdi = n, rsi = q, rdx = flat */

        /* rax = current cell base: q + 56*i  (byte offsets relative to rax)
         *   p_{i-2} : +32     u_i    : +120
         *   p_{i-1} : +88     p_i    : +144,  gamma_i : +152
         *   u_{i+1} : +176    p_{i+1}: +200,  p_{i+2} : +256
         */
        mov     %rsi, %rax
        mov     %rdx, %r8               /* r8 = output pointer        */
        mov     %rdi, %rcx              /* rcx = loop counter         */
        test    %rcx, %rcx
        jz      .Ldone

        /* Load loop-invariant constants into xmm8-xmm15 */
        movapd  .Labs_mask(%rip), %xmm8     /* abs mask                  */
        movsd   .Leta(%rip), %xmm9          /* eta   = 1e-99             */
        movsd   .Lc085(%rip), %xmm10        /* 0.85                      */
        movsd   .Lten(%rip), %xmm11         /* 10   = 1/0.10             */
        movsd   .Lc075(%rip), %xmm12        /* 0.75                      */
        movsd   .Ltwo(%rip), %xmm13         /* 2    = 1/0.50             */
        movsd   .Lone(%rip), %xmm14         /* 1.0                       */
        movsd   .Lzero(%rip), %xmm15        /* 0.0                       */

.Lloop:
        /* dp = abs(p_{i+1} - p_{i-1}) */
        movsd   200(%rax), %xmm0
        subsd   88(%rax), %xmm0
        andpd   %xmm8, %xmm0            /* xmm0 = dp                  */
        movapd  %xmm0, %xmm2            /* keep dp for Z computation  */

        /* b = dp / max(eta, abs(p_{i+2} - p_{i-2})) */
        movsd   256(%rax), %xmm1
        subsd   32(%rax), %xmm1
        andpd   %xmm8, %xmm1
        maxsd   %xmm9, %xmm1            /* denominator, at least eta  */
        divsd   %xmm1, %xmm0            /* xmm0 = b                   */

        /* a = max(0, min(1, (0.85 - b) / 0.10)) */
        movapd  %xmm10, %xmm3
        subsd   %xmm0, %xmm3            /* 0.85 - b                   */
        mulsd   %xmm11, %xmm3           /* divide by 0.10             */
        minsd   %xmm14, %xmm3           /* min(1, .)                  */
        maxsd   %xmm15, %xmm3           /* max(0, .) -> xmm3 = a      */

        /* Z = dp / (gamma_i * p_i) */
        movsd   144(%rax), %xmm4        /* p_i                        */
        mulsd   152(%rax), %xmm4        /* gamma_i * p_i              */
        divsd   %xmm4, %xmm2            /* xmm2 = Z                   */

        /* 2 * (0.75 - Z)  ==  (0.75 - Z) / (0.75 - 0.25) */
        movapd  %xmm12, %xmm5
        subsd   %xmm2, %xmm5            /* 0.75 - Z                   */
        mulsd   %xmm13, %xmm5           /* divide by 0.50             */

        /* condition: u_{i+1} < u_i ? */
        movsd   176(%rax), %xmm6        /* u_{i+1}                    */
        comisd  120(%rax), %xmm6        /* compare u_{i+1} with u_i   */
        jb      .Lshock
        movapd  %xmm14, %xmm0           /* f = 1                      */
        jmp     .Lstore
.Lshock:
        minsd   %xmm14, %xmm5           /* min(1, (0.75-Z)/0.50)      */
        maxsd   %xmm3, %xmm5            /* max(a, .)                  */
        movapd  %xmm5, %xmm0            /* f                          */
.Lstore:
        movsd   %xmm0, (%r8)            /* flat[i] = f                */

        add     $56, %rax               /* advance one cell (7 doubles) */
        add     $8, %r8
        dec     %rcx
        jnz     .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align  16
.Labs_mask:
        .quad   0x7FFFFFFFFFFFFFFF      /* clear sign bit of a double */
        .quad   0
        .align  8
.Leta:  .double 1e-99
.Lc085: .double 0.85
.Lten:  .double 10.0
.Lc075: .double 0.75
.Ltwo:  .double 2.0
.Lone:  .double 1.0
.Lzero: .double 0.0
