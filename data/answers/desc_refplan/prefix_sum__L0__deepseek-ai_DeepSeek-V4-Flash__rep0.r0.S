/* prefix_sum: compute inclusive prefix sums */
    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xorl %eax, %eax          /* running sum = 0 */
    xorl %ecx, %ecx          /* i = 0 */
    testq %rdi, %rdi
    jle .Ldone               /* if n <= 0, return */
.Lloop:
    movq (%rsi,%rcx,8), %r8  /* load a[i] */
    addq %r8, %rax           /* s += a[i] */
    movq %rax, (%rdx,%rcx,8) /* out[i] = s */
    incq %rcx
    cmpq %rdi, %rcx
    jl .Lloop
.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
