    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    pushq %rbx                  # save callee-saved register

    # rdi = n, rsi = a, rdx = out
    # Compute vector_chunks = n/4 and remainder = n%4
    movq %rdi, %rcx
    shrq $2, %rcx               # rcx = n/4 (vector chunks)
    movq %rdi, %r8
    andq $3, %r8                # r8 = remainder (0..3)

    xorq %rbx, %rbx             # running total = 0

    # If no vector chunks, skip to scalar part
    testq %rcx, %rcx
    jz .Lscalar

    # Process 4 longs per iteration
.Lvector_loop:
    # Load 4 longs from a into ymm0
    vmovdqu (%rsi), %ymm0

    # Compute in-group prefix sum:
    # ymm0 = (a0, a1, a2, a3)
    # Shift right by 8 bytes (1 element) → (0, a0, a1, a2)
    vpslldq $8, %ymm0, %ymm1
    vpaddq %ymm0, %ymm1, %ymm2   # ymm2 = (a0, a0+a1, a1+a2, a2+a3)

    # Shift right by 16 bytes (2 elements) → (0,0,a0,a0+a1)
    vpslldq $16, %ymm2, %ymm3
    vpaddq %ymm2, %ymm3, %ymm4   # ymm4 = (a0, a0+a1, a0+a1+a2, a0+a1+a2+a3)

    # Extract group total (last element) to rax using vmovq + permute
    vpermq $0xFF, %ymm4, %ymm5  # broadcast last element to all lanes
    vmovq %xmm5, %rax           # rax = a0+a1+a2+a3

    # rbx currently = previous total
    # We need to broadcast previous total before adding group total
    vpbroadcastq %rbx, %ymm5    # broadcast previous total

    # Add offset to prefix
    vpaddq %ymm4, %ymm5, %ymm6
    vmovdqu %ymm6, (%rdx)       # store to out

    # Update running total
    addq %rax, %rbx

    # Advance pointers
    addq $32, %rsi
    addq $32, %rdx

    # Decrement loop counter and loop if not done
    decq %rcx
    jnz .Lvector_loop

.Lscalar:
    # Handle remainder (0..3 elements)
    testq %r8, %r8
    jz .Ldone

.Lscalar_loop:
    movq (%rsi), %rax           # load a[i]
    addq %rax, %rbx             # running sum
    movq %rbx, (%rdx)           # store out[i]
    addq $8, %rsi
    addq $8, %rdx
    decq %r8
    jnz .Lscalar_loop

.Ldone:
    popq %rbx
    ret

    .size prefix_sum, .-prefix_sum
