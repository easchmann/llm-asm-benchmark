    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorq %rcx, %rcx          /* i = 0 */
    xorq %r8, %r8            /* sum = 0 */
.Lloop:
    cmpq %rdi, %rcx          /* i >= n? */
    jge .Ldone
    movq (%rsi,%rcx,8), %rax /* load a[i] */
    addq %rax, %r8           /* sum += a[i] */
    movq %r8, (%rdx,%rcx,8)  /* out[i] = sum */
    incq %rcx
    jmp .Lloop
.Ldone:
    ret
.size prefix_sum, .-prefix_sum
