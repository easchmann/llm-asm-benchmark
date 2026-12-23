    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    xorl    %ecx, %ecx          # i = 0
    xorq    %rax, %rax          # running sum = 0
    testq   %rdi, %rdi
    jle     .Ldone              # guard: n <= 0 (n >= 1 in practice)

.Lloop:
    addq    (%rsi,%rcx,8), %rax # sum += a[i]
    movq    %rax, (%rdx,%rcx,8) # out[i] = sum  (64-bit two's complement, wraps)
    incq    %rcx                # i++
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
