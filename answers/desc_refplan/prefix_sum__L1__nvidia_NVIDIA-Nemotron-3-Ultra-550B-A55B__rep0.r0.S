/* prefix_sum.S
 * Inclusive prefix sum: out[i] = sum_{k=0..i} a[k]
 * System V AMD64 ABI: n in %rdi, a in %rsi, out in %rdx
 */

.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    /* Running sum in %rax, index in %rcx */
    xorl    %eax, %eax            /* sum = 0 */
    xorl    %ecx, %ecx            /* i = 0 */

    testq   %rdi, %rdi            /* n <= 0 ? (spec says n>=1, but be safe) */
    jle     .Lreturn

.Lloop:
    addq    (%rsi,%rcx,8), %rax   /* sum += a[i] */
    movq    %rax, (%rdx,%rcx,8)   /* out[i] = sum */
    incq    %rcx                  /* i++ */
    cmpq    %rdi, %rcx            /* i < n ? */
    jne     .Lloop

.Lreturn:
    ret
.size prefix_sum, .-prefix_sum
