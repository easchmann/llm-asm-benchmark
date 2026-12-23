    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # rdi = n
    # rsi = a
    # rdx = out

    # Initialize running sum to 0
    xorq %rax, %rax

    # Check if n <= 0 (though problem says n >= 1, be safe)
    testq %rdi, %rdi
    jle .Ldone

    # Initialize index to 0
    xorq %rcx, %rcx

.Lloop:
    # Load a[i] where i is in %rcx
    movq (%rsi, %rcx, 8), %r8
    # rax = rax + a[i]
    addq %r8, %rax
    # Store to out[i]
    movq %rax, (%rdx, %rcx, 8)

    # Increment i
    incq %rcx

    # Loop while i < n
    cmpq %rcx, %rdi
    jl .Lloop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
