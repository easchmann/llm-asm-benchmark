/* histogram(long n, const long *data, long nbins, long *hist)
 * SysV ABI: rdi=n, rsi=data, rdx=nbins, rcx=hist
 * Counts occurrences of each value (0..nbins-1) present in data.
 */

    .globl  histogram
    .text
    .p2align 4
histogram:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r12          /* r12 = n */
    movq    %rsi, %r13          /* r13 = data */
    movq    %rdx, %rbp          /* rbp = nbins */
    movq    %rcx, %rbx          /* rbx = hist */

    /* ---- zero hist[0..nbins-1] with AVX (32 bytes/store) ---- */
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %rbx, %rdi
    movq    %rbp, %rcx
    movq    %rcx, %rax
    shrq    $2, %rax            /* rax = nbins / 4  (4 longs = 32 bytes) */
    jz      .zero_tail
.zero_4:
    vmovdqu %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .zero_4
.zero_tail:
    andq    $3, %rcx            /* remaining longs: 0..3 */
    jz      .zero_done
.zero_1:
    movq    $0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .zero_1
.zero_done:

    /* ---- counting loop ---- */
    xorl    %eax, %eax          /* i = 0 */
    testq   %r12, %r12
    jle     .done
    movq    %r12, %rdx
    andq    $1, %rdx            /* rdx = n & 1 */
    jz      .count_even

    movq    (%r13), %rcx
    incl    (%rbx,%rcx,8)
    movq    $1, %rax
    cmpq    %rax, %r12
    je      .done

.count_even:
    movq    %r12, %rcx
    subq    %rax, %rcx
    shrq    $1, %rcx
.count_loop:
    movq    (%r13,%rax,8), %rdx
    incl    (%rbx,%rdx,8)
    movq    8(%r13,%rax,8), %rdx
    incl    (%rbx,%rdx,8)
    addq    $2, %rax
    decq    %rcx
    jnz     .count_loop

.done:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
