    .text
    .p2align 4, 0x90
    .globl histogram
    .type histogram, @function

histogram:
    /* Save arguments before using arg registers for rep stosq. */
    movq    %rcx, %r9           /* r9 = hist */
    movq    %rdi, %r8           /* r8 = n */

    /* hist[0 .. nbins-1] = 0 */
    movq    %rdx, %rcx          /* rcx = nbins */
    movq    %r9, %rdi           /* rdi = hist */
    xorl    %eax, %eax
    rep stosq

    /* Restore n and accumulate histogram entries. */
    movq    %r8, %rdi           /* rdi = n */
    xorl    %ecx, %ecx          /* rcx = i */

.Lcount_loop:
    movq    (%rsi,%rcx,8), %rax /* rax = data[i] */
    incq    (%r9,%rax,8)        /* hist[data[i]]++ */
    incq    %rcx
    cmpq    %rcx, %rdi
    jne     .Lcount_loop

    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
