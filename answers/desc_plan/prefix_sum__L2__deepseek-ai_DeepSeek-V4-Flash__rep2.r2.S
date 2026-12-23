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

    # Compute in-group prefix sum using 256-bit shifts.
    # Shift right by 8 bytes (1 element) → (0, a0, a1, a2)
    vpsrlq $8, %ymm0, %ymm1    # WRONG: this shifts bits, not bytes. We need byte shift.
    # Instead use vpermq to shuffle elements.

    # Use vpermq with masks to build shifted vectors.
    # ymm0 = (a0, a1, a2, a3)
    # Shift by 1 element: (0, a0, a1, a2) => vpermq mask 0x39? Let's use vperm2i128 or vpermq.
    # For 256-bit, vpermq with mask 0x39 gives (a3, a0, a1, a2) but we need (0,a0,a1,a2).
    # Simpler: use vpsllq/vpsrlq on 128-bit halves separately, or do it in 128-bit mode.

    # We can do in 128-bit: use xmm registers, then combine.
    vmovdqu (%rsi), %xmm0       # low 128 bits: (a0,a1)
    vmovdqu 16(%rsi), %xmm1     # high 128 bits: (a2,a3) as a separate 128-bit

    # Process low 2 elements (a0,a1)
    # prefix low: (a0, a0+a1)
    vpslldq $8, %xmm0, %xmm2    # (0, a0)
    vpaddq %xmm0, %xmm2, %xmm2  # (a0, a0+a1)

    # Process high 2 elements (a2,a3)
    vpslldq $8, %xmm1, %xmm3    # (0, a2)
    vpaddq %xmm1, %xmm3, %xmm3  # (a2, a2+a3)

    # Now build full prefix:
    # We need (a0, a0+a1, a0+a1+a2, a0+a1+a2+a3)
    # First combine low and high with offset from low total.
    # Low total = second element of xmm2 = a0+a1
    # We need high prefix to add low total to both high elements.
    vmovq %xmm2, %rax           # rax = a0 (low) - wait, we need second element.
    # Use pextrq? But in 64-bit mode we can use vpextrq.
    vpextrq $1, %xmm2, %rax     # rax = a0+a1 (low group total)

    # Broadcast low total to both high elements
    vpbroadcastq %rax, %xmm4
    vpaddq %xmm3, %xmm4, %xmm3  # (a0+a1+a2, a0+a1+a2+a3)

    # Combined prefix in ymm: low xmm2, high xmm3
    vinsertf128 $1, %xmm3, %ymm2, %ymm5

    # Now ymm5 = (a0, a0+a1, a0+a1+a2, a0+a1+a2+a3)

    # Extract group total (last element) to rax
    vpextrq $3, %ymm5, %rax     # rax = a0+a1+a2+a3

    # rbx = previous total
    # Add offset for this group: broadcast previous total
    vpbroadcastq %rbx, %ymm6
    vpaddq %ymm5, %ymm6, %ymm7
    vmovdqu %ymm7, (%rdx)

    # Update running total
    addq %rax, %rbx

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
