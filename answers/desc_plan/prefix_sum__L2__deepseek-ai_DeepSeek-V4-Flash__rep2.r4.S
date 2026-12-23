    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    pushq %rbx                  # save callee-saved register

    # rdi = n, rsi = a, rdx = out
    movq %rdi, %rcx
    shrq $2, %rcx               # rcx = n/4 (vector chunks)
    movq %rdi, %r8
    andq $3, %r8                # r8 = remainder (0..3)

    xorq %rbx, %rbx             # running total = 0

    testq %rcx, %rcx
    jz .Lscalar

    # Process 4 longs per iteration
.Lvector_loop:
    # Load 4 longs from a into ymm0
    vmovdqu (%rsi), %ymm0

    # ymm0 = (a0, a1, a2, a3)
    # Compute in-group prefix sum:
    # Step 1: shift right by 1 element (64 bits)
    vpslldq $8, %ymm0, %ymm1    # ymm1 = (0, a0, a1, a2)
    
    # Step 2: add to get partial sums
    vpaddq %ymm0, %ymm1, %ymm2  # ymm2 = (a0, a0+a1, a1+a2, a2+a3)
    
    # Step 3: shift right by 2 elements
    vpslldq $16, %ymm2, %ymm3   # ymm3 = (0, 0, a0, a0+a1)
    
    # Step 4: add to get full prefix
    vpaddq %ymm2, %ymm3, %ymm4  # ymm4 = (a0, a0+a1, a0+a1+a2, a0+a1+a2+a3)

    # ymm4 is the in-group prefix sum
    # Extract the last element (group total) to rax
    vextracti128 $1, %ymm4, %xmm5  # xmm5 = high 128 bits (a2, a3 processed)
    vpextrq $1, %xmm5, %rax        # rax = a0+a1+a2+a3 (group total)

    # Broadcast previous total (rbx) and add
    vpbroadcastq %rbx, %ymm6
    vpaddq %ymm4, %ymm6, %ymm7
    
    # Store result
    vmovdqu %ymm7, (%rdx)

    # Update running total with group total
    addq %rax, %rbx

    # Advance pointers
    addq $32, %rsi
    addq $32, %rdx
    decq %rcx
    jnz .Lvector_loop

.Lscalar:
    testq %r8, %r8
    jz .Ldone

.Lscalar_loop:
    movq (%rsi), %rax
    addq %rax, %rbx
    movq %rbx, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %r8
    jnz .Lscalar_loop

.Ldone:
    popq %rbx
    ret

    .size prefix_sum, .-prefix_sum
