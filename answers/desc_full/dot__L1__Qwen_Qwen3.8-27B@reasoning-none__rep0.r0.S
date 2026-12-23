.text
.globl dot
.type dot, @function
dot:
    # System V calling convention:
    #   %rdi = n
    #   %rsi = x
    #   %rdx = y
    #   return in %xmm0

    # Load the double pointers into registers
    # We'll use %rsi and %rdx for x and y pointers respectively

    # Initialize accumulator to 0.0
    xorps %xmm0, %xmm0

    # We need a loop counter. Use %rdi as n, but we need to preserve it?
    # Actually, %rdi is the first argument (n). We can use it as the loop counter.
    # But we need to be careful: we'll decrement it.

    # Let's save the pointers:
    #   %rsi -> x
    #   %rdx -> y
    #   %rdi -> n (we'll use it as counter)

    # We'll use a simple loop:
    #   while n > 0:
    #       acc += x[i] * y[i]
    #       i++
    #       n--

    # Check if n == 0 (though problem says n >= 1, but let's be safe)
    test $0, %rdi
    jz .Ldone

.Lloop:
    # Load x[i] and y[i]
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2

    # Multiply and add
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    # Advance pointers
    addq $8, %rsi
    addq $8, %rdx

    # Decrement counter
    decq %rdi

    # Check if done
    jnz .Lloop

.Ldone:
    ret

.size dot, .-dot
