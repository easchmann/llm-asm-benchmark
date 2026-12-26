    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xorl %ecx, %ecx               # i = 0 (index)
    xorl %r8d, %r8d               # running sum (low 32 bits, but we'll use 64-bit via r8)
    # Actually we want 64-bit running sum. Let's use %r8 as 64-bit running sum.
    xor %r8, %r8

    # Vectorized version for long? We can process 4 longs at a time with AVX2 (256-bit).
    # But for simplicity and correctness, we'll do scalar loop.
    # The problem says we may use vector, but not required.
    
    # Loop iterating over n elements
.Lloop:
    cmp %rdi, %rcx
    jge .Ldone
    movq (%rsi,%rcx,8), %rax     # a[i]
    addq %rax, %r8                # sum += a[i]
    movq %r8, (%rdx,%rcx,8)       # out[i] = sum
    incq %rcx
    jmp .Lloop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
