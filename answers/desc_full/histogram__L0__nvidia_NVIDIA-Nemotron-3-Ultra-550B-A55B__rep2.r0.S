/* histogram.S - x86-64 histogram implementation */
#include <linux/unistd.h>

.text
.globl histogram
.type histogram, @function

histogram:
    /* 
     * Arguments (System V AMD64 ABI):
     *   rdi = n (number of data elements)
     *   rsi = data (const long*)
     *   rdx = nbins (number of bins)
     *   rcx = hist (long*)
     */

    /* Save callee-saved registers we will use */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to non-volatile registers for convenience */
    movq %rdi, %r14      /* n */
    movq %rsi, %r13      /* data */
    movq %rdx, %r12      /* nbins */
    movq %rcx, %rbp      /* hist */

    /* ============================================================
     * Phase 1: Zero the histogram array (hist[0..nbins-1] = 0)
     * ============================================================ */

    /* Use AVX2 (YMM) for fast zeroing: 4 longs per 32-byte store */
    vxorps %ymm0, %ymm0, %ymm0      /* ymm0 = 0 */

    movq %r12, %rax                 /* rax = nbins */
    shrq $2, %rax                   /* rax = nbins / 4 (number of YMM stores) */
    testq %rax, %rax
    jz .Lzero_scalar                /* If nbins < 4, skip vector zeroing */

    /* Vector zeroing loop: 4 bins per iteration */
    movq %rbp, %rdi                 /* rdi = hist (destination) */
.Lzero_vec:
    vmovdqu %ymm0, (%rdi)           /* store 4 zeros (unaligned) */
    addq $32, %rdi                  /* advance by 32 bytes (4 longs) */
    decq %rax
    jnz .Lzero_vec

    /* Handle remaining bins (nbins % 4) */
    movq %r12, %rax
    andq $3, %rax                   /* rax = nbins % 4 */
    testq %rax, %rax
    jz .Lzero_done

.Lzero_scalar:
    /* Scalar zeroing for remainder or small nbins */
    movq %rbp, %rdi                 /* rdi = hist */
.Lzero_scalar_loop:
    movq $0, (%rdi)
    addq $8, %rdi
    decq %rax
    jnz .Lzero_scalar_loop

.Lzero_done:

    /* ============================================================
     * Phase 2: Build histogram: for i=0..n-1: hist[data[i]]++
     * ============================================================ */

    /* Main loop: process 4 elements per iteration (unrolled) */
    movq %r14, %rax                 /* rax = n */
    shrq $2, %rax                   /* rax = n / 4 */
    testq %rax, %rax
    jz .Lhist_scalar                /* If n < 4, skip vectorized loop */

    /* Registers for unrolled loop:
     *   r13 = data (source)
     *   rbp = hist (destination base)
     *   rax = loop counter (n/4)
     */
.Lhist_loop4:
    /* Load 4 data elements (scalar loads, but we can use 64-bit loads) */
    movq (%r13), %r8                /* data[i]   */
    movq 8(%r13), %r9               /* data[i+1] */
    movq 16(%r13), %r10             /* data[i+2] */
    movq 24(%r13), %r11             /* data[i+3] */

    /* Increment corresponding histogram bins */
    incq (%rbp,%r8,8)
    incq (%rbp,%r9,8)
    incq (%rbp,%r10,8)
    incq (%rbp,%r11,8)

    addq $32, %r13                  /* advance data pointer by 4*8 = 32 bytes */
    decq %rax
    jnz .Lhist_loop4

    /* Handle remaining elements (n % 4) */
    movq %r14, %rax
    andq $3, %rax                   /* rax = n % 4 */
    testq %rax, %rax
    jz .Lhist_done

.Lhist_scalar:
    /* Scalar loop for remainder or small n */
    movq %r14, %rax                 /* rax = n (if we skipped vector loop) */
.Lhist_scalar_loop:
    movq (%r13), %r8                /* load data[i] */
    incq (%rbp,%r8,8)               /* hist[data[i]]++ */
    addq $8, %r13                   /* next data element */
    decq %rax
    jnz .Lhist_scalar_loop

.Lhist_done:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size histogram, .-histogram
