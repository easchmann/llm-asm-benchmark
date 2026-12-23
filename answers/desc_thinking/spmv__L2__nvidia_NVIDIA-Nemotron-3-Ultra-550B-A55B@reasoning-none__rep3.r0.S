#include <immintrin.h>

.section .text
.balign 32
.globl spmv
.type spmv, @function

spmv:
    /* Arguments in registers per System V AMD64 ABI:
     *   rdi = nrows
     *   rsi = ncols
     *   rdx = rowptr
     *   rcx = col
     *   r8  = val
     *   r9  = x
     * Stack (rsp+8) = y
     */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14          /* nrows */
    movq    %rsi, %r13          /* ncols (unused except for bounds, not needed) */
    movq    %rdx, %r12          /* rowptr */
    movq    %rcx, %rbx          /* col */
    movq    %r8,  %r10          /* val */
    movq    %r9,  %r11          /* x */
    movq    56(%rsp), %r9       /* y (6*8=48 saved regs + 8 ret addr = 56) */

    testq   %r14, %r14
    jle     .L_done

    xorq    %rax, %rax          /* row index i = 0 */

.L_outer_loop:
    /* rowptr[i] and rowptr[i+1] */
    movq    (%r12,%rax,8), %rdi         /* rowptr[i] */
    movq    8(%r12,%rax,8), %rsi        /* rowptr[i+1] */
    subq    %rdi, %rsi                  /* rsi = row_len */
    je      .L_row_empty                /* empty row */

    /* Initialize sum = 0.0 */
    vxorpd  %ymm0, %ymm0, %ymm0         /* ymm0 = 4 partial sums */
    vxorpd  %ymm1, %ymm1, %ymm1         /* ymm1 = 4 partial sums */
    vxorpd  %ymm2, %ymm2, %ymm2         /* ymm2 = 4 partial sums */
    vxorpd  %ymm3, %ymm3, %ymm3         /* ymm3 = 4 partial sums */

    /* Pointers for this row */
    leaq    (%r10,%rdi,8), %r8          /* val + rowptr[i] */
    leaq    (%rbx,%rdi,8), %rcx         /* col + rowptr[i] */
    leaq    (%r11,0), %rdx              /* x base */

    /* Process 4 elements per iteration (1 per accumulator) */
    cmpq    $4, %rsi
    jl      .L_tail_scalar

.L_vec_loop:
    /* Load 4 column indices */
    movq    (%rcx), %rdi
    movq    8(%rcx), %rbp
    movq    16(%rcx), %r15
    movq    24(%rcx), %r14

    /* Load 4 values */
    vmovupd (%r8), %ymm4                /* load 4 doubles */

    /* Gather 4 x[col] - scalar loads */
    vmovsd  (%rdx,%rdi,8), %xmm5
    vmovsd  (%rdx,%rbp,8), %xmm6
    vmovsd  (%rdx,%r15,8), %xmm7
    vmovsd  (%rdx,%r14,8), %xmm8

    /* Multiply and accumulate */
    vmulpd  %ymm4, %ymm5, %ymm5         /* broadcast? no - use scalar approach */
    /* Better: use scalar mulsd for each */
    /* Actually, let's do scalar FMA for each element */
    /* We have val in ymm4 (4 doubles), x in xmm5-8 (low 64 bits) */
    /* Extract val elements */
    vmovsd  %xmm4, %xmm9                /* val[0] */
    vextractf128 $1, %ymm4, %xmm10      /* val[2:3] */
    vmovsd  %xmm10, %xmm11              /* val[2] */
    vextractf128 $1, %ymm4, %xmm10      /* wait, need better extract */

    /* Simpler: use scalar loads for val too */
    jmp     .L_scalar_fma

.L_scalar_fma:
    /* Redo with scalar approach for clarity and correctness */
    vxorpd  %xmm0, %xmm0, %xmm0         /* sum0 */
    vxorpd  %xmm1, %xmm1, %xmm1         /* sum1 */
    vxorpd  %xmm2, %xmm2, %xmm2         /* sum2 */
    vxorpd  %xmm3, %xmm3, %xmm3         /* sum3 */

    /* r8 = val ptr, rcx = col ptr, rdx = x base, rsi = remaining count */
    /* Process 4 at a time */
    subq    $4, %rsi
    jl      .L_scalar_cleanup_4

.L_loop4:
    /* Load 4 vals */
    vmovsd  (%r8), %xmm4
    vmovsd  8(%r8), %xmm5
    vmovsd  16(%r8), %xmm6
    vmovsd  24(%r8), %xmm7

    /* Load 4 cols */
    movq    (%rcx), %rdi
    movq    8(%rcx), %rbp
    movq    16(%rcx), %r15
    movq    24(%rcx), %r14

    /* Load 4 x values */
    vmovsd  (%rdx,%rdi,8), %xmm8
    vmovsd  (%rdx,%rbp,8), %xmm9
    vmovsd  (%rdx,%r15,8), %xmm10
    vmovsd  (%rdx,%r14,8), %xmm11

    /* FMA: sum += val * x */
    vfmadd231sd %xmm4, %xmm8, %xmm0
    vfmadd231sd %xmm5, %xmm9, %xmm1
    vfmadd231sd %xmm6, %xmm10, %xmm2
    vfmadd231sd %xmm7, %xmm11, %xmm3

    addq    $32, %r8
    addq    $32, %rcx
    subq    $4, %rsi
    jge     .L_loop4

.L_scalar_cleanup_4:
    addq    $4, %rsi
    jz      .L_reduce_sums

.L_scalar_loop:
    vmovsd  (%r8), %xmm4
    movq    (%rcx), %rdi
    vmovsd  (%rdx,%rdi,8), %xmm5
    vfmadd231sd %xmm4, %xmm5, %xmm0
    addq    $8, %r8
    addq    $8, %rcx
    decq    %rsi
    jne     .L_scalar_loop

.L_reduce_sums:
    /* Horizontal add of 4 sums */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)         /* y[i] = sum */

    jmp     .L_next_row

.L_row_empty:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)

.L_next_row:
    incq    %rax
    cmpq    %r14, %rax
    jne     .L_outer_loop

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv

