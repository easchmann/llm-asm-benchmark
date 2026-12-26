/* histogram.S - x86-64 histogram implementation using AVX2 for zeroing */
#include <linux/unistd.h>

.text
.globl histogram
.type histogram, @function

histogram:
    /* Prologue: save callee-saved registers (6 pushes = 48 bytes, keeps 16-byte alignment) */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Argument registers (System V AMD64):
       rdi = n, rsi = data, rdx = nbins, rcx = hist */
    movq    %rdi, %rbx        /* rbx = n (preserved for histogram loop) */
    movq    %rsi, %r12        /* r12 = data base pointer */
    movq    %rdx, %r13        /* r13 = nbins (preserved for zeroing) */
    movq    %rcx, %r14        /* r14 = hist base pointer */

    /* ---------- Zero hist array (nbins elements) ---------- */
    /* Vectorized zeroing with 256-bit stores (4 longs per store) */
    movq    %r13, %r15        /* r15 = nbins */
    shrq    $2, %r15          /* r15 = nbins / 4 (number of YMM stores) */
    movq    %r14, %rsi        /* rsi = current write pointer into hist */
    vxorpd  %ymm0, %ymm0, %ymm0   /* ymm0 = 0 */

.Lzero_vec:
    testq   %r15, %r15
    jz      .Lzero_scalar
    vmovdqa %ymm0, (%rsi)     /* store 4 zeros */
    addq    $32, %rsi         /* advance by 32 bytes (4 * 8) */
    decq    %r15
    jnz     .Lzero_vec

.Lzero_scalar:
    /* Scalar remainder for (nbins % 4) elements */
    movq    %r13, %r15        /* r15 = nbins */
    andq    $3, %r15          /* r15 = nbins % 4 */
    jz      .Lhist_init       /* no remainder */
    xorq    %rax, %rax        /* rax = 0 */

.Lzero_scalar_loop:
    movq    %rax, (%rsi)      /* store single zero */
    addq    $8, %rsi
    decq    %r15
    jnz     .Lzero_scalar_loop

    /* ---------- Histogram update ---------- */
.Lhist_init:
    movq    %r12, %rsi        /* rsi = data read pointer */
    movq    %rbx, %rcx        /* rcx = n */
    shrq    $2, %rcx          /* rcx = n / 4 (unrolled iterations) */
    movq    %rbx, %rax
    andq    $3, %rax
    movq    %rax, %rbx        /* rbx = n % 4 (scalar remainder) */

    testq   %rcx, %rcx
    jz      .Lhist_scalar

.Lhist_unrolled:
    /* Load 4 data elements */
    movq    (%rsi), %rax
    movq    8(%rsi), %rdx
    movq    16(%rsi), %r8
    movq    24(%rsi), %r9
    addq    $32, %rsi         /* advance data pointer by 4 elements */

    /* Increment corresponding histogram bins */
    incq    (%r14, %rax, 8)
    incq    (%r14, %rdx, 8)
    incq    (%r14, %r8, 8)
    incq    (%r14, %r9, 8)

    decq    %rcx
    jnz     .Lhist_unrolled

.Lhist_scalar:
    testq   %rbx, %rbx
    jz      .Ldone

.Lhist_scalar_loop:
    movq    (%rsi), %rax
    addq    $8, %rsi
    incq    (%r14, %rax, 8)
    decq    %rbx
    jnz     .Lhist_scalar_loop

.Ldone:
    /* Epilogue: restore callee-saved registers in reverse order */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size histogram, .-histogram
