/*
 * Sparse Matrix-Vector Multiplication (SpMV) in CSR format
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 * 
 * x86-64 implementation using AVX2 for vectorized computation
 * AT&T syntax, GNU assembler, System V calling convention
 */

#include <immintrin.h>

#define ALIGNMENT 32
#define VECTOR_SIZE 4  // 4 doubles per AVX2 register

.section .rodata
.align ALIGNMENT
.LC_zero:
    .quad 0, 0, 0, 0

.section .text
.align 16
.globl spmv
.type spmv, @function

spmv:
    /* 
     * Register allocation (System V ABI):
     * %rdi = nrows
     * %rsi = ncols
     * %rdx = rowptr
     * %rcx = col
     * %r8  = val
     * %r9  = x
     * Stack: 8(%rsp) = y
     */
    
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    /* Load arguments */
    movq    %rdi, %r12        /* nrows */
    movq    8(%rsp), %rdi     /* y (from stack) */
    movq    %rsi, %r13        /* ncols */
    movq    %rdx, %r14        /* rowptr */
    movq    %rcx, %r15        /* col */
    /* %r8 = val, %r9 = x already in registers */
    
    /* Initialize loop counter i = 0 */
    xorq    %rax, %rax
    testq   %r12, %r12
    jle     .L_exit
    
    .align 16
.L_row_loop:
    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%r14,%rax,8), %rbx      /* rowptr[i] */
    movq    8(%r14,%rax,8), %rcx     /* rowptr[i+1] */
    
    /* Compute nnz = rowptr[i+1] - rowptr[i] */
    subq    %rbx, %rcx
    je      .L_empty_row             /* Empty row */
    
    /* Initialize accumulator to zero */
    vxorpd  %ymm0, %ymm0, %ymm0      /* sum_vec = 0 */
    vxorpd  %ymm1, %ymm1, %ymm1      /* high part of sum (for final reduction) */
    
    /* Setup pointers to val and col arrays for this row */
    leaq    (%r8,%rbx,8), %rdx       /* val + rowptr[i] */
    leaq    (%r15,%rbx,8), %rsi      /* col + rowptr[i] */
    
    /* Vectorized loop - process 4 elements at a time */
    movq    %rcx, %rbp
    shrq    $2, %rbp                 /* nnz / 4 */
    je      .L_scalar_loop
    
    .align 16
.L_vector_loop:
    /* Load 4 column indices */
    vmovdqu (%rsi), %ymm2            /* Load 4 longs (col indices) */
    
    /* We need to extract each column index and gather x values */
    /* Since AVX2 doesn't have direct scatter/gather for doubles, we do scalar loads */
    /* But we can vectorize the val loads and FMAs */
    
    /* Load 4 values */
    vmovupd (%rdx), %ymm3            /* val[k:k+3] */
    
    /* Prefetch next iteration */
    prefetcht0 32(%rdx)
    prefetcht0 32(%rsi)
    prefetcht0 64(%r9)
    
    /* Process 4 elements */
    /* Element 0 */
    movq    (%rsi), %r10
    vmovsd  (%r9,%r10,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vfmadd231pd %ymm4, %ymm3, %ymm0
    
    /* Element 1 */
    movq    8(%rsi), %r10
    vmovsd  (%r9,%r10,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vfmadd231pd %ymm4, %ymm3, %ymm0
    
    /* Element 2 */
    movq    16(%rsi), %r10
    vmovsd  (%r9,%r10,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vfmadd231pd %ymm4, %ymm3, %ymm0
    
    /* Element 3 */
    movq    24(%rsi), %r10
    vmovsd  (%r9,%r10,8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vfmadd231pd %ymm4, %ymm3, %ymm0
    
    addq    $32, %rdx                /* Advance val pointer by 4*8 */
    addq    $32, %rsi                /* Advance col pointer by 4*8 */
    decq    %rbp
    jne     .L_vector_loop
    
    /* Horizontal reduction of ymm0 */
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x1, %ymm0, %ymm0, %ymm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    /* Remaining elements (nnz % 4) */
    movq    %rcx, %rbp
    andq    $3, %rbp
    je      .L_store_result
    
.L_scalar_loop:
    /* Scalar cleanup loop */
    movq    (%rsi), %r10
    vmovsd  (%rdx), %xmm4
    vmulsd  (%r9,%r10,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rdx
    addq    $8, %rsi
    decq    %rbp
    jne     .L_scalar_loop
    
.L_store_result:
    vmovsd  %xmm0, (%rdi,%rax,8)     /* y[i] = sum */
    
.L_next_row:
    incq    %rax
    cmpq    %r12, %rax
    jl      .L_row_loop
    
.L_empty_row:
    /* Handle empty row */
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    jmp     .L_next_row
    
.L_exit:
    /* Restore registers and return */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
