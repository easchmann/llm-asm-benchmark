/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * Counts occurrences of each value in data[0..n-1] and stores
 * counts in hist[0..nbins-1].
 *
 * System V x86-64 calling convention:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 *
 * Callee-saved registers (rbx, rbp, r12-r15) must be preserved.
 */

    .text
    .globl histogram
    .type histogram, @function
histogram:
    /* Save callee-saved registers we plan to use: r12, r13 */
    pushq   %r12
    pushq   %r13
    /* We'll also use r14 and r15, save those too */
    pushq   %r14
    pushq   %r15

    /*
     * rdi = n
     * rsi = data
     * rdx = nbins
     * rcx = hist
     */

    /* Zero out the histogram: hist[0..nbins-1] = 0 */
    movq    %rdx, %r12        /* r12 = nbins */
    testq   %r12, %r12
    je      zero_done

    movq    $0, %rax
    movq    $0, %r8           /* index for zeroing */
zero_loop:
    cmpq    %r12, %r8
    je      zero_done
    movq    %rax, (%rcx,%r8,8)
    incq    %r8
    jmp     zero_loop
zero_done:

    /* Iterate over data and increment hist[data[i]] */
    movq    %rdi, %r13        /* r13 = n */
    testq   %r13, %r13
    je      count_done

    movq    $0, %r14          /* r14 = index i */
count_loop:
    cmpq    %r13, %r14
    je      count_done
    /* val = data[i] */
    movq    (%rsi,%r14,8), %r15
    /* hist[val]++ */
    movq    (%rcx,%r15,8), %rax
    incq    %rax
    movq    %rax, (%rcx,%r15,8)
    incq    %r14
    jmp     count_loop
count_done:

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12

    ret

    .size histogram, .-histogram
