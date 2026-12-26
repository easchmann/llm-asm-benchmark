.section .text
.globl histogram
.type histogram, @function
histogram:
    /* Clear histogram: for b in 0..nbins-1, hist[b] = 0 */
    /* rdx = nbins, rcx = hist */
    xorq %rax, %rax          /* rax = bin index = 0 */
clear_loop:
    cmpq %rax, %rdx          /* compare rax and nbins */
    jle clear_done           /* if rax >= nbins, done (since rax increments by 1) */
    movq $0, (%rcx, %rax, 8) /* hist[rax] = 0 */
    incq %rax
    jmp clear_loop
clear_done:

    /* Count elements: for i in 0..n-1, hist[data[i]]++ */
    /* rdi = n, rsi = data, rcx = hist */
    xorq %rax, %rax          /* rax = data index = 0 */
count_loop:
    cmpq %rax, %rdi          /* compare rax and n */
    jle count_done           /* if rax >= n, done */
    movq (%rsi, %rax, 8), %r8 /* r8 = data[rax] */
    incq (%rcx, %r8, 8)      /* hist[r8]++ */
    incq %rax
    jmp count_loop
count_done:

    ret
.size histogram, .-histogram
