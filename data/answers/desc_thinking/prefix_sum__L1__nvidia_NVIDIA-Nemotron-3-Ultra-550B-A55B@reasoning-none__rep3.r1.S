.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # %rdi = n (count)
    # %rsi = a (input pointer)
    # %rdx = out (output pointer)
    movq %rdi, %r10         # n
    movq %rsi, %r11         # a
    movq %rdx, %r12         # out

    testq %r10, %r10
    jle .Lexit              # n <= 0 (should not happen per spec n>=1)

    # Zero accumulator (running sum) in xmm0
    vxorpd %xmm0, %xmm0, %xmm0

    cmpq $4, %r10
    jl .Lscalar             # n < 4, handle with scalar loop

    # Vectorized loop: process 4 elements (256 bits / 64 bits = 4) per iteration
    movq %r10, %rax
    shrq $2, %rax           # rax = n / 4 (iteration count)
    testq %rax, %rax
    je .Lscalar

.Lvec_loop:
    # Load 4 elements from input
    vmovupd (%r11), %xmm1

    # Compute inclusive prefix sum within the vector (xmm1 = [a0, a1, a2, a3])
    # Step 1: Add adjacent pairs (stride 1)
    # xmm2 = [a1, a0, a3, a2] (swap adjacent)
    vpermilpd $0b01011011, %xmm1, %xmm2  # imm8 = 0x5B
    vaddpd %xmm1, %xmm2, %xmm2           # xmm2 = [a0+a1, a1+a0, a2+a3, a3+a2]
    # Step 2: Add pairs of pairs (stride 2) to get inclusive scan
    # xmm3 = [a2+a3, a2+a3, a0+a1, a0+a1] (swap 64-bit halves)
    vpermilpd $0b10100110, %xmm2, %xmm3  # imm8 = 0xA6
    vaddpd %xmm2, %xmm3, %xmm1           # xmm1 = inclusive scan [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add running sum (xmm0, broadcasted) to the inclusive scan
    vaddpd %xmm0, %xmm1, %xmm1

    # Store results
    vmovupd %xmm1, (%r12)

    # Update running sum: broadcast last element (index 3) of xmm1 to all lanes of xmm0
    vpermilpd $0xFF, %xmm1, %xmm0        # Broadcast element 3

    # Advance pointers
    addq $32, %r11                  # a += 4 * 8
    addq $32, %r12                  # out += 4 * 8

    decq %rax
    jne .Lvec_loop

    # Handle remainder elements (n % 4)
    movq %r10, %rax
    andq $3, %rax                   # rax = n % 4
    testq %rax, %rax
    je .Lexit

    # Extract scalar running sum from xmm0 (all lanes identical)
    vmovq %xmm0, %rax
    movq %rax, %rbx                 # rbx = running sum
    movq %rax, %rcx                 # rcx = remainder count

.Lscalar_rem:
    movq (%r11), %rax
    addq %rax, %rbx
    movq %rbx, (%r12)
    addq $8, %r11
    addq $8, %r12
    decq %rcx
    jne .Lscalar_rem
    jmp .Lexit

.Lscalar:
    # Scalar fallback for n < 4
    xorq %rax, %rax                 # running sum = 0
    movq %r10, %rcx                 # count
.Lscalar_loop:
    movq (%r11), %rbx
    addq %rbx, %rax
    movq %rax, (%r12)
    addq $8, %r11
    addq $8, %r12
    decq %rcx
    jne .Lscalar_loop

.Lexit:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size prefix_sum, .-prefix_sum
