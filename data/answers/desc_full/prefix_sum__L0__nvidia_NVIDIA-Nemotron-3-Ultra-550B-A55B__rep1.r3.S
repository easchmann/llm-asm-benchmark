.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Arguments: rdi = n, rsi = a, rdx = out
    mov %rdi, %rcx          # rcx = n
    xor %rax, %rax          # rax = running_sum = 0

    test %rcx, %rcx
    jz .Ldone               # n >= 1 per spec, but handle gracefully

.Lvector_loop:
    # Process 2 elements per iteration (128-bit / 16 bytes)
    cmp $2, %rcx
    jl .Lscalar_loop

    # Load 2 elements from a (unaligned)
    movdqu (%rsi), %xmm0

    # Inclusive prefix sum within the 128-bit register
    movdqa %xmm0, %xmm1     # copy
    pslldq $8, %xmm1        # shift left 8 bytes: [a0, 0] -> adds a0 to high lane
    paddq %xmm1, %xmm0      # xmm0 = [a0, a0+a1]

    # Broadcast running_sum (rax) to both 64-bit lanes of xmm1
    movq %rax, %xmm1        # xmm1 = [running_sum, ?]
    punpcklqdq %xmm1, %xmm1 # xmm1 = [running_sum, running_sum]

    # Add running_sum to both elements
    paddq %xmm1, %xmm0

    # Store to out (unaligned)
    movdqu %xmm0, (%rdx)

    # Update running_sum with the last element of the pair (offset 8)
    movq 8(%rdx), %rax

    # Advance pointers
    add $16, %rsi
    add $16, %rdx
    sub $2, %rcx
    jmp .Lvector_loop

.Lscalar_loop:
    # Handle remaining single element (if n is odd)
    test %rcx, %rcx
    jz .Ldone
    mov (%rsi), %r8
    add %r8, %rax
    mov %rax, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jmp .Lscalar_loop

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
