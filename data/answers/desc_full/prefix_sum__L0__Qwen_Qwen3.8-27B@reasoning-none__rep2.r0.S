    .globl prefix_sum
    .text
    .p2align 4

prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # System V ABI:
    #   rdi = n
    #   rsi = a
    #   rdx = out
    #
    # We compute prefix sum in place:
    #   s = 0
    #   for i in 0..n-1: s += a[i]; out[i] = s
    #
    # We'll do a simple loop. Since prefix sum is inherently serial,
    # we can't easily vectorize it. Let's just do a scalar loop.
    #
    # However, we can try to unroll a bit or use a simple loop.
    
    testq %rdi, %rdi
    je  .Ldone

    # Set up:
    #   %rax = a pointer (input)
    #   %rcx = out pointer (output)
    #   %r8  = n (counter)
    #   %r9  = running sum s
    #
    # We'll use a loop that processes one element at a time.
    
    movq  %rsi, %rax       # a
    movq  %rdx, %rcx       # out
    movq  %rdi, %r8        # n
    xorq  %r9, %r9         # s = 0

.Lloop:
    movq  (%rax), %r10     # r10 = a[i]
    addq  %r10, %r9        # s += a[i]
    movq  %r9, (%rcx)      # out[i] = s
    leaq  8(%rax), %rax    # a++
    leaq  8(%rcx), %rcx    # out++
    decq  %r8              # i--
    jnz   .Lloop

.Ldone:
    ret
