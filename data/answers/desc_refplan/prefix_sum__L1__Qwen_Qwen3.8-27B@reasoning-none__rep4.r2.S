    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # void prefix_sum(long n, const long *a, long *out)
    # rdi = n, rsi = a, rdx = out

    # Initialize running sum to 0
    xorq %rax, %rax

    # If n <= 0, return immediately
    testq %rdi, %rdi
    jle .Ldone

.Lloop:
    # Load a[i] from *rsi
    movq (%rsi), %r8
    # rax += a[i]
    addq %r8, %rax
    # Store rax to *rdx
    movq %rax, (%rdx)
    # Advance pointers
    leaq 8(%rsi), %rsi
    leaq 8(%rdx), %rdx
    # Decrement counter
    decq %rdi
    # Loop while counter > 0
    jne .Lloop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
