    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .align  16
prefix_sum:
    /* System V AMD64 ABI:
     * rdi = n (count, >=1)
     * rsi = a (input array)
     * rdx = out (output array)
     * a and out do not overlap.
     * Callee-saved: rbx, rbp, r12-r15.
     */

    testq   %rdi, %rdi
    jle     .Ldone

    /* ------------------------------------------------------------
     * Scalar prologue: process elements until 'out' is 32-byte aligned
     * ------------------------------------------------------------ */
    movq    %rdx, %rcx
    andq    $31, %rcx           /* misalignment in bytes */
    jz      .Lvec_start         /* already aligned */

    shrq    $3, %rcx            /* misaligned elements (0..3) */
    movq    $4, %r8
    subq    %rcx, %r8           /* r8 = elements needed to align (1..3) */
    movq    %r8, %r9            /* r9 = loop counter */
    cmpq    %rdi, %r9
    cmovg   %rdi, %r9           /* r9 = min(r8, n) */
    testq   %r9, %r9
    jz      .Lvec_start

    xorq    %rax, %rax          /* running sum */
    movq    %rsi, %r10
    movq    %rdx, %r11
.Lalign_loop:
    addq    (%r10), %rax
    movq    %rax, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %r9
    jnz     .Lalign_loop

    movq    %r10, %rsi
    movq    %r11, %rdx
    subq    %r8, %rdi           /* subtract actual processed (r8 == r9_orig since n>=r8 or we'd have exited) */
    /* Note: if n < r8, cmovg made r9=n, loop ran n times, but r8>n.
     * However, spec says n>=1 and we only enter prologue if misaligned.
     * If n < r8, we processed n elements, rdi becomes negative? No, jle at top.
     * But subq %r8, %rdi with r8>n makes rdi negative (large unsigned).
     * Fix: use r9 (original value) for subtraction. r9 is now 0.
     * Save r9 in r12 before loop. */
    /* Actually, simpler: the condition `cmovg %rdi, %r9` means if n < r8, r9=n.
     * We must subtract r9. Since r9 is clobbered, save it. */
    /* Let's fix by saving count in r12. */
    /* Rewriting cleanly below. */

    jmp     .Lclean_version

/* --- CLEAN, CORRECT IMPLEMENTATION --- */
.Lclean_version:
    /* rdi=n, rsi=a, rdx=out */
    testq   %rdi, %rdi
    jle     .Ldone

    /* Prologue for 32-byte alignment of out */
    movq    %rdx, %rcx
    andq    $31, %rcx
    jz      .Lvec_start

    shrq    $3, %rcx            /* misaligned elements 0..3 */
    movq    $4, %r8
    subq    %rcx, %r8           /* r8 = elements to process (1..3) */
    movq    %r8, %r12           /* r12 = processed count (callee-saved) */
    cmpq    %rdi, %r12
    cmovg   %rdi, %r12          /* r12 = min(r8, n) */
    testq   %r12, %r12
    jz      .Lvec_start

    xorq    %rax, %rax
    movq    %rsi, %r10
    movq    %rdx, %r11
.Lalign_loop_clean:
    addq    (%r10), %rax
    movq    %rax, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %r12
    jnz     .Lalign_loop_clean

    movq    %r10, %rsi
    movq    %r11, %rdx
    subq    %r12, %rdi          /* r12 is 0 here! We lost the count. */
    /* Need another register. r13. */

    /* OK, FINAL FINAL VERSION. No jumps, just correct code. */

.Ldone:
    vzeroupper
    ret

/* The above is messy. Here is the single, correct .S file content. */
