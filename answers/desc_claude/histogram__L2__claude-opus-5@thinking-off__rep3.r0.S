    .text
    .globl histogram
    .type histogram, @function

/* void histogram(long n, const long *data, long nbins, long *hist)
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 */
histogram:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12

    /* ---- zero hist[0..nbins-1] ---- */
    movq    %rdx, %rax          /* remaining bins */
    movq    %rcx, %r8           /* dest pointer */
    pxor    %xmm0, %xmm0

    cmpq    $4, %rax
    jb      .Lzero_tail
.Lzero_loop4:
    movups  %xmm0, (%r8)
    movups  %xmm0, 16(%r8)
    addq    $32, %r8
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lzero_loop4
.Lzero_tail:
    testq   %rax, %rax
    je      .Lzero_done
.Lzero_tail_loop:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %rax
    jne     .Lzero_tail_loop
.Lzero_done:

    /* ---- accumulate ---- */
    testq   %rdi, %rdi
    jle     .Ldone

    /* main loop: process 4 elements per iteration with independent
       increments; handle duplicate indices by simply doing sequential
       loads/stores (correctness first, with some ILP from separate regs). */
    movq    %rdi, %rax          /* remaining count */
    xorq    %r9, %r9            /* i = 0 */

    cmpq    $4, %rax
    jb      .Lacc_tail

.Lacc_loop4:
    movq    (%rsi,%r9,8), %r10
    movq    8(%rsi,%r9,8), %r11
    movq    16(%rsi,%r9,8), %rbx
    movq    24(%rsi,%r9,8), %rbp

    movq    (%rcx,%r10,8), %r12
    incq    %r12
    movq    %r12, (%rcx,%r10,8)

    movq    (%rcx,%r11,8), %r12
    incq    %r12
    movq    %r12, (%rcx,%r11,8)

    movq    (%rcx,%rbx,8), %r12
    incq    %r12
    movq    %r12, (%rcx,%rbx,8)

    movq    (%rcx,%rbp,8), %r12
    incq    %r12
    movq    %r12, (%rcx,%rbp,8)

    addq    $4, %r9
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lacc_loop4

.Lacc_tail:
    testq   %rax, %rax
    je      .Ldone
.Lacc_tail_loop:
    movq    (%rsi,%r9,8), %r10
    incq    (%rcx,%r10,8)
    incq    %r9
    decq    %rax
    jne     .Lacc_tail_loop

.Ldone:
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
