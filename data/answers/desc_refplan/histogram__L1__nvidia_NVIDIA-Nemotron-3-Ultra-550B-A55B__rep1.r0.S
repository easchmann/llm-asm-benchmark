.section .text
.globl histogram
.type histogram, @function

histogram:
    /* Zero out hist array */
    xorl    %eax, %eax            /* bin index = 0 */
zero_loop:
    cmpq    %rdx, %rax            /* compare index with nbins */
    jge     count_loop            /* if index >= nbins, done zeroing */
    movq    $0, (%rcx,%rax,8)     /* hist[index] = 0 */
    incq    %rax
    jmp     zero_loop

    /* Count elements */
count_loop:
    xorl    %eax, %eax            /* data index = 0 */
data_loop:
    cmpq    %rdi, %rax            /* compare index with n */
    jge     done                  /* if index >= n, done counting */
    movq    (%rsi,%rax,8), %r8    /* r8 = data[index] */
    incq    (%rcx,%r8,8)          /* hist[r8]++ */
    incq    %rax
    jmp     data_loop

done:
    ret

.size histogram, .-histogram
