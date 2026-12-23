/* ni_flattening: x86-64 System V, GNU as (AT&T syntax) */
/* void ni_flattening(long n, const double *q, double *flat) */
/* rdi = n, rsi = q, rdx = flat */
/* r8 walks the cells: r8 = q + 56*i points at cell i-2 (cell index i-2 sits at q + 7*i doubles). */
/* Cell offsets from r8 (7 doubles = 56 bytes per cell):
     cell i-2: +0    cell i-1: +56   cell i: +112   cell i+1: +168   cell i+2: +224
   Within a cell: density +0, x-vel +8, y-vel +16, z-vel +24, pressure +32, gamma +40, energy +48 */

        .section .rodata
        .p2align 4
absmask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
        .p2align 3
c_085:  .double 0.85
c_010:  .double 0.10
c_075:  .double 0.75
c_050:  .double 0.50
c_one:  .double 1.0
c_tiny: .double 1e-99

        .text
        .globl ni_flattening
        .type ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi
        jle     4f
        xorl    %ecx, %ecx              /* i = 0 */
        movq    %rsi, %r8               /* r8 -> cell i-2 (= cell -2 for i=0) */

1:      /* d = |p(i+1) - p(i-1)| */
        movsd   200(%r8), %xmm0         /* p(i+1) */
        subsd   88(%r8), %xmm0          /* - p(i-1) */
        andpd   absmask(%rip), %xmm0    /* xmm0 = d */

        /* e = max(|p(i+2) - p(i-2)|, 1e-99) */
        movsd   256(%r8), %xmm2         /* p(i+2) */
        subsd   32(%r8), %xmm2          /* - p(i-2) */
        andpd   absmask(%rip), %xmm2
        maxsd   c_tiny(%rip), %xmm2

        /* b = d / e */
        movapd  %xmm0, %xmm3
        divsd   %xmm2, %xmm3            /* xmm3 = b */

        /* z = d / (gamma(i) * p(i)) */
        movsd   152(%r8), %xmm4         /* gamma(i) */
        mulsd   144(%r8), %xmm4         /* * p(i) */
        movapd  %xmm0, %xmm5
        divsd   %xmm4, %xmm5            /* xmm5 = z */

        /* if u(i+1) < u(i) compute, else flat = 1 */
        movsd   120(%r8), %xmm7         /* u(i) */
        movsd   176(%r8), %xmm6         /* u(i+1) */
        ucomisd %xmm6, %xmm7            /* flags for u(i) vs u(i+1) */
        jbe     2f                      /* not (u(i) > u(i+1)) -> flat = 1 (also covers NaN) */

        /* f1 = clamp((0.85 - b) / 0.10, 0, 1) */
        movsd   c_085(%rip), %xmm8
        subsd   %xmm3, %xmm8
        divsd   c_010(%rip), %xmm8
        xorpd   %xmm9, %xmm9
        maxsd   %xmm9, %xmm8
        minsd   c_one(%rip), %xmm8

        /* f2 = min((0.75 - z) / 0.50, 1) */
        movsd   c_075(%rip), %xmm10
        subsd   %xmm5, %xmm10
        divsd   c_050(%rip), %xmm10
        minsd   c_one(%rip), %xmm10

        /* flat = min(max(f1, f2), 1) */
        maxsd   %xmm10, %xmm8
        minsd   c_one(%rip), %xmm8
        jmp     3f

2:      movsd   c_one(%rip), %xmm8      /* flat = 1 */

3:      movsd   %xmm8, (%rdx,%rcx,8)    /* flat[i] = xmm8 */
        addq    $56, %r8                /* advance to next cell window */
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      1b

4:      ret
        .size ni_flattening, .-ni_flattening

        .section .note.GNU-stack,"",@progbits
