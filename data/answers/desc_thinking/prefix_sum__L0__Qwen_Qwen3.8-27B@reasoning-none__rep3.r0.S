    .file   "prefix_sum.S"
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    # Arguments (System V ABI, x86-64):
    #   %rdi = n
    #   %rsi = a (input array)
    #   %rdx = out (output array)

    # If n == 0, just return (though spec says n >= 1, be safe)
    cmpq    $0, %rdi
    jle     .Ldone

    # Initialize sum to 0
    xorq    %r8, %r8        # r8 = s (accumulator)
    # We'll use %rax as index counter
    xorq    %rax, %rax      # rax = i

.Lloop:
    # Load a[i]
    movq    (%rsi, %rax, 8), %rcx
    # s += a[i]
    addq    %rcx, %r8
    # out[i] = s
    movq    %r8, (%rdx, %rax, 8)
    # i++
    incq    %rax
    # loop if i < n
    cmpq    %rax, %rdi
    jl      .Lloop

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
