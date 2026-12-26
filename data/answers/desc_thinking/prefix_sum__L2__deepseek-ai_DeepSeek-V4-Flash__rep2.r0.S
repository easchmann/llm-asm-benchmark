.globl prefix_sum
.type prefix_sum, @function

.text
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # handle n >= 1

    # For small n, use scalar loop
    # But we can vectorize: process 4 longs at a time with SSE2.
    # But for simplicity and correctness, we'll do scalar loop
    # but optimize with unrolling if desired. We'll use a simple loop.

    # Copy n to rcx
    mov %rdi, %rcx
    xor %rax, %rax          # running sum = 0

    # Check if n == 0? but n>=1 per spec.
    test %rcx, %rcx
    jz .Ldone

    # initialize index = 0
    xor %r8, %r8            # i = 0

.Lloop:
    # load a[i]
    mov (%rsi, %r8, 8), %r9
    add %r9, %rax            # sum += a[i]
    mov %rax, (%rdx, %r8, 8) # out[i] = sum
    inc %r8
    dec %rcx
    jnz .Lloop

.Ldone:
    ret
.size prefix_sum, .-prefix_sum

.section .note.GNU-stack,"",@progbits
