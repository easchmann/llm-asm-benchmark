/* prefix_sum: compute cumulative sum of a into out */
.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    xorl %ecx, %ecx          /* i = 0 */
    xorl %eax, %eax          /* sum = 0 */

.Lloop:
    addq (%rsi,%rcx,8), %rax  /* sum += a[i] */
    movq %rax, (%rdx,%rcx,8)  /* out[i] = sum */
    incq %rcx
    cmpq %rdi, %rcx           /* while (i != n) */
    jne .Lloop

    ret
.size prefix_sum, .-prefix_sum
