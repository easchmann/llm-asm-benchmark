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
    # We'll use %rcx as index counter
    xorq    %rcx, %rcx      # rcx = i
    # We'll use %rax as a temporary for loading
    movq    %rsi, %r9       # r9 = pointer to a (we'll advance this)
    movq    %rdx, %r10      # r10 = pointer to out (we'll advance this)

.Lloop:
    # Load a[i]
    movq    (%r9), %rax
    # s += a[i]
    addq    %rax, %r8
    # out[i] = s
    movq    %r8, (%r10)
    # Advance pointers
    leaq    8(%r9), %r9
    leaq    8(%r10), %r10
    # i++
    incq    %rcx
    # loop if i < n
    cmpq    %rcx, %rdi
    jl      .Lloop

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
