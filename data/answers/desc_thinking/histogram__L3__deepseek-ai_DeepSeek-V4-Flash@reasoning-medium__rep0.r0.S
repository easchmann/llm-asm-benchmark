/* histogram.S */
.text
.globl histogram
.type histogram, @function

/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 *
 * System V calling convention:
 *   rdi = n
 *   rsi = data
 *   rdx = nbins
 *   rcx = hist
 *
 * Counts occurrences of each value (0..nbins-1) in data
 * and stores counts in hist. hist is zeroed first.
 */

.histogram:
histogram:
    /* Save callee-saved registers we will use */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    /* Preserve arguments in callee-saved registers */
    movq %rdi, %rbx          /* rbx = n */
    movq %rsi, %r12          /* r12 = data */
    movq %rdx, %r13          /* r13 = nbins */
    movq %rcx, %r14          /* r14 = hist */

    /* Zero out hist */
    movq %r14, %rdi          /* destination = hist */
    xorl %eax, %eax          /* value = 0 */
    movq %r13, %rcx          /* count = nbins */
    rep stosq                /* fill hist with zeros */

    /* Count loop */
    xorl %ecx, %ecx          /* i = 0 */
    testq %rbx, %rbx
    jz .L_done

.L_count_loop:
    movq (%r12,%rcx,8), %rax   /* load data[i] */
    incq (%r14,%rax,8)         /* hist[data[i]]++ */
    incq %rcx
    cmpq %rbx, %rcx
    jl .L_count_loop

.L_done:
    /* Restore callee-saved registers and return */
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size histogram, .-histogram
