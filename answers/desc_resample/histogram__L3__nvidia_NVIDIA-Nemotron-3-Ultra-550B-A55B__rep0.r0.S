/*
 * histogram - Compute histogram of values in data array.
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * x86-64 System V ABI:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 */
#include <stddef.h>

.text
.global histogram
.type histogram, @function
.align 16
histogram:
    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Parameters: n in %rdi, data in %rsi, nbins in %rdx, hist in %rcx */
    movq    %rdi, %r14        /* %r14 = n */
    movq    %rsi, %r15        /* %r15 = data */
    movq    %rdx, %r12        /* %r12 = nbins */
    movq    %rcx, %r13        /* %r13 = hist */

    /* Zero the histogram array using AVX2 256-bit stores (4 longs per store) */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %rax        /* rax = nbins */
    movq    %r13, %rdi        /* rdi = hist (destination) */
    shrq    $2, %rax          /* rax = nbins / 4 */
    testq   %rax, %rax
    jz      1f
    .align 4
0:
    vmovdqu %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     0b
1:
    /* Handle remainder bins (0..3) */
    andq    $3, %r12
    testq   %r12, %r12
    jz      2f
    .align 4
1:
    movq    $0, (%rdi)
    addq    $8, %rdi
    decq    %r12
    jnz     1b

    /* Main counting loop: process data array */
2:
    movq    %r14, %rcx        /* rcx = n */
    movq    %r15, %rsi        /* rsi = data */
    movq    %r13, %rdi        /* rdi = hist (base) */
    testq   %rcx, %rcx
    jz      3f

    /* Process 4 elements per iteration to reduce loop overhead */
    movq    %rcx, %rax
    shrq    $2, %rax          /* rax = n / 4 */
    testq   %rax, %rax
    jz      2f

    .align 4
1:
    /* Load 4 indices */
    movq    (%rsi), %r8
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    addq    $32, %rsi

    /* Increment corresponding bins */
    incq    (%rdi, %r8, 8)
    incq    (%rdi, %r9, 8)
    incq    (%rdi, %r10, 8)
    incq    (%rdi, %r11, 8)

    decq    %rax
    jnz     1b

    /* Handle remainder elements (0..3) */
2:
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      3f
    .align 4
1:
    movq    (%rsi), %rax
    addq    $8, %rsi
    incq    (%rdi, %rax, 8)
    decq    %rcx
    jnz     1b

3:
    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size histogram, .-histogram
