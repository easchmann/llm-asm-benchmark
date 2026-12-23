/* trmv: y = L * x for lower triangular matrix L (row-major, n x n)
   void trmv(long n, const double *L, const double *x, double *y)
   System V AMD64 ABI:
     %rdi = n
     %rsi = L
     %rdx = x
     %rcx = y
*/

    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    movq    %rdi, %r14        /* r14 = n */
    movq    %rsi, %rbp        /* rbp = L base */
    movq    %rdx, %r12        /* r12 = x base */
    movq    %rcx, %rbx        /* rbx = y base */

    xorl    %r13d, %r13d      /* r13 = i (outer loop index), start at 0 */

.L_outer_loop:
    cmpq    %r14, %r13
    jge     .L_done

    /* Compute L_row = L + i * n */
    /* Use %rax as temporary for i * n */
    movq    %r13, %rax
    imulq   %r14, %rax        /* rax = i * n */
    leaq    (%rbp, %rax, 8), %r15  /* r15 = pointer to L[i][0] */

    /* Initialize vector accumulator to zero */
    vpxor   %ymm4, %ymm4

    /* Initialize scalar tail accumulator to zero */
    vpxor   %xmm5, %xmm5

    /* k = i + 1: number of elements in the dot product */
    movq    %r13, %r11
    incq    %r11              /* r11 = k = i + 1 */

    /* x pointer starts at base of x */
    movq    %r12, %r12        /* r12 will be x_ptr (already base) */

    /* Vector loop: process chunks of 4 doubles */
.L_vec_loop:
    cmpq    $4, %r11
    jl      .L_scalar_loop

    /* Load 4 doubles from L_row into ymm0 */
    vmovupd (%r15), %ymm0

    /* Load 4 doubles from x_ptr into ymm1 */
    vmovupd (%r12), %ymm1

    /* Multiply */
    vmulpd  %ymm1, %ymm0, %ymm0

    /* Accumulate into ymm4 */
    vaddpd  %ymm0, %ymm4, %ymm4

    /* Advance pointers */
    addq    $32, %r15         /* L_row += 4 doubles */
    addq    $32, %r12         /* x_ptr += 4 doubles */
    subq    $4, %r11          /* k -= 4 */

    jmp     .L_vec_loop

.L_scalar_loop:
    testq   %r11, %r11
    je      .L_sum

    /* Load 1 double from L_row */
    movsd   (%r15), %xmm0

    /* Load 1 double from x_ptr */
    movsd   (%r12), %xmm1

    /* Multiply */
    mulsd   %xmm1, %xmm0

    /* Add to scalar accumulator */
    addsd   %xmm0, %xmm5

    /* Advance pointers */
    addq    $8, %r15
    addq    $8, %r12
    decq    %r11

    jmp     .L_scalar_loop

.L_sum:
    /* Horizontal sum of ymm4 */
    /* ymm4 = [a, b, c, d] where a = sum of products[0], etc.
       We need a + b + c + d. */
    /* Extract high 128 bits */
    vextractf128 $1, %ymm4, %xmm6
    /* Add low 128 bits to high: xmm4 = [a+c, b+d, a+c, b+d] */
    vaddpd  %xmm6, %xmm4, %xmm4

    /* Now xmm4 = [a+c, b+d, a+c, b+d] */
    /* We want (a+c) + (b+d) = a+b+c+d */
    /* Shuffle: swap the two 64-bit halves in the low 128 bits */
    /* vshufpd $1, %xmm4, %xmm6 gives [b+d, a+c, b+d, a+c] */
    vshufpd $1, %xmm4, %xmm6

    /* Add scalar part: first, get the sum of the two 64-bit lanes */
    /* xmm4[0] = a+c, xmm6[0] = b+d (after shuffle, lane 0 of xmm6 is lane 1 of xmm4) */
    /* Actually: vshufpd $1 does: dst[i] = src[(i+1) mod 2] for each 64-bit pair within 128-bit chunks */
    /* For xmm4 = [a+c, b+d, a+c, b+d] (each lane is a double):
       Lane 0: a+c
       Lane 1: b+d
       Lane 2: a+c
       Lane 3: b+d
       vshufpd $1, %xmm4, %xmm6:
       Result lane 0 = src lane 1 = b+d
       Result lane 1 = src lane 0 = a+c
       Result lane 2 = src lane 3 = b+d
       Result lane 3 = src lane 2 = a+c
       So xmm6 = [b+d, a+c, b+d, a+c] */

    /* Now add lane 0 of xmm4 and lane 0 of xmm6: (a+c) + (b+d) = a+b+c+d */
    vaddsd  %xmm6, %xmm4, %xmm4
    /* xmm4[0] = a+b+c+d */

    /* Add scalar tail accumulator */
    addsd   %xmm5, %xmm4, %xmm4

    /* Store result to y[i] */
    movq    %r13, %rax
    shlq    $3, %rax
    movsd   %xmm4, (%rbx, %rax)

    /* Clean up upper halves of ymm registers to avoid AVX->SSE penalty */
    vzeroupper

    /* Next iteration */
    incq    %r13
    jmp     .L_outer_loop

.L_done:
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmv, .-trmv
