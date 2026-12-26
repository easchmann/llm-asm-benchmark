/* prefix_sum: void prefix_sum(long n, const long *a, long *out) */
.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    xorl %eax, %eax          /* s = 0 */
    xorl %ecx, %ecx          /* i = 0 */

.Lloop:
    cmpq %rdi, %rcx          /* i < n ? */
    jge .Ldone
    movq (%rsi,%rcx,8), %r8  /* a[i] */
    addq %r8, %rax           /* s += a[i] */
    movq %rax, (%rdx,%rcx,8) /* out[i] = s */
    incq %rcx
    jmp .Lloop

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
