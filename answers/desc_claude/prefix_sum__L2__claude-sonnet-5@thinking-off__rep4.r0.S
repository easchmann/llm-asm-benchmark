.globl prefix_sum
.text
prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rax, %rax      /* running sum */
    xorq    %rcx, %rcx      /* index */

.Lloop:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
