    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %ecx, %ecx          /* index i */
    xorl    %eax, %eax          /* running sum */

.Lloop:
    addq    (%rsi,%rcx,8), %rax /* sum += a[i] */
    movq    %rax, (%rdx,%rcx,8) /* out[i] = sum */
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
