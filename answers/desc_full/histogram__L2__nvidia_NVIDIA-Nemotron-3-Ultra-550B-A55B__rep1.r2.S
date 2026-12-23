/* histogram.S - Compute histogram of 64-bit integers
 *
 * void histogram(long n, const long *data, long nbins, long *hist);
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 * Uses AVX2 for zeroing the histogram array.
 * Avoids %rbp as scratch register and rep stosq for robustness.
 */

.text
.globl histogram
.type histogram, @function
.align 16
histogram:
    /* Save callee-saved registers: RBX, R12, R13, R14 */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Move arguments to callee-saved registers */
    movq    %rdi, %rbx        /* rbx = n */
    movq    %rsi, %r12        /* r12 = data */
    movq    %rdx, %r13        /* r13 = nbins */
    movq    %rcx, %r14        /* r14 = hist */

    /* ------------------------------------------------------------
     * Zero the histogram array (hist[0..nbins-1] = 0)
     * ------------------------------------------------------------ */
    vxorpd  %ymm0, %ymm0, %ymm0        /* YMM0 = 0 */

    movq    %r13, %rax                 /* rax = nbins */
    shrq    $2, %rax                   /* rax = nbins / 4 (number of 256-bit stores) */
    testq   %rax, %rax
    jz      1f                         /* jump if no full vectors */

    movq    %r14, %rdi                 /* rdi = hist */
0:  vmovdqu %ymm0, (%rdi)              /* store 4 zeros (32 bytes) */
    addq    $32, %rdi                  /* advance by 32 bytes */
    decq    %rax
    jnz     0b

1:  /* Handle remainder bins (nbins % 4) */
    movq    %r13, %rcx                 /* rcx = nbins */
    andq    $3, %rcx                   /* rcx = nbins % 4 */
    testq   %rcx, %rcx
    jz      zero_done

    /* rdi points to first remainder element (or hist if vector loop skipped) */
    xorq    %rax, %rax                 /* rax = 0 */
2:  movq    %rax, (%rdi)               /* store zero */
    addq    $8, %rdi
    decq    %rcx
    jnz     2b

zero_done:

    /* ------------------------------------------------------------
     * Count occurrences: for each data[i], hist[data[i]]++
     * ------------------------------------------------------------ */
    movq    %r12, %rsi                 /* rsi = data */
    movq    %r14, %rdi                 /* rdi = hist */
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
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size histogram, .-histogram

.section .note.GNU-stack,"",@progbits
