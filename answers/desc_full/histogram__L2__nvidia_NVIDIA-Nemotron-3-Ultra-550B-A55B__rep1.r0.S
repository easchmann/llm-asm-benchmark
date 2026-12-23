/* histogram.S - Compute histogram of 64-bit integers
 *
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 * Uses AVX2 for zeroing the histogram array.
 */

#include <stddef.h>

.text
.globl histogram
.type histogram, @function
.align 16
histogram:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    /* Move arguments to callee-saved registers */
    movq    %rdi, %rbx        /* n */
    movq    %rsi, %rbp        /* data */
    movq    %rdx, %r12        /* nbins */
    movq    %rcx, %r13        /* hist */

    /* ------------------------------------------------------------
     * Zero the histogram array (hist[0..nbins-1] = 0)
     * ------------------------------------------------------------ */
    vxorpd  %ymm0, %ymm0, %ymm0        /* YMM0 = 0 */

    movq    %r12, %rax                 /* rax = nbins */
    shrq    $2, %rax                   /* rax = nbins / 4 (number of 256-bit stores) */
    testq   %rax, %rax
    jz      1f                         /* jump if no full vectors */

    movq    %r13, %rdi                 /* rdi = hist */
0:  vmovdqu %ymm0, (%rdi)              /* store 4 zeros */
    addq    $32, %rdi                  /* advance by 32 bytes */
    decq    %rax
    jnz     0b

1:  andq    $3, %r12                   /* r12 = nbins % 4 */
    testq   %r12, %r12
    jz      zero_done

    /* rdi already points to the first remaining element */
    movq    %r12, %rcx                 /* rcx = remainder count */
    xorq    %rax, %rax                 /* rax = 0 */
    cld
    rep stosq                          /* store remainder zeros */

zero_done:

    /* ------------------------------------------------------------
     * Count occurrences: for each data[i], hist[data[i]]++
     * ------------------------------------------------------------ */
    movq    %rbp, %rsi                 /* rsi = data */
    movq    %r13, %rdi                 /* rdi = hist */
    movq    %rbx, %rcx                 /* rcx = n */
    testq   %rcx, %rcx
    jz      count_done

    /* Process 4 elements per iteration */
    movq    %rcx, %rax
    shrq    $2, %rax                   /* rax = n / 4 */
    jz      count_remainder

count_loop4:
    movq    (%rsi), %r8
    movq    8(%rsi), %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11

    incq    (%rdi, %r8, 8)
    incq    (%rdi, %r9, 8)
    incq    (%rdi, %r10, 8)
    incq    (%rdi, %r11, 8)

    addq    $32, %rsi
    decq    %rax
    jnz     count_loop4

count_remainder:
    andq    $3, %rcx                   /* rcx = n % 4 */
    jz      count_done

count_loop1:
    movq    (%rsi), %r8
    incq    (%rdi, %r8, 8)
    addq    $8, %rsi
    decq    %rcx
    jnz     count_loop1

count_done:

    /* Clean up AVX state before returning */
    vzeroupper

    /* Restore callee-saved registers */
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size histogram, .-histogram

.section .note.GNU-stack,"",@progbits
