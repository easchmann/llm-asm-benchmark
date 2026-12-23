/* prefix_sum: out[i] = sum_{j=0..i} a[j] */
.globl prefix_sum
.text
prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    test %rdi, %rdi          /* if n == 0, return (though n >= 1) */
    jz   .Ldone

    xorl %eax, %eax          /* running sum = 0 */
    xorl %ecx, %ecx          /* i = 0 */

.Lloop:
    cmpq %rdi, %rcx          /* while (i < n) */
    jge  .Ldone

    movq (%rsi,%rcx,8), %r8  /* load a[i] */
    addq %r8, %rax           /* sum += a[i] */
    movq %rax, (%rdx,%rcx,8) /* out[i] = sum */

    incq %rcx
    jmp  .Lloop

.Ldone:
    ret
