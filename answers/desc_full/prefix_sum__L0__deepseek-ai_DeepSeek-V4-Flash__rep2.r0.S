.globl prefix_sum
prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    # Use xmm0 to accumulate the running sum (scalar 64-bit)
    vxorpd %xmm0, %xmm0, %xmm0        # sum = 0.0   (but we treat as 64-bit int via ymm0)

    # We'll use ymm1 (4 x 64-bit) to hold prefix sums for 4 elements at a time
    # Use ymm2 as a temporary
    # We process 4 at a time using AVX2
    xor %rax, %rax                     # i = 0
    mov %rdi, %rcx
    shr $2, %rcx                       # number of 4-element chunks
    jz .Lloop_scalar                   # if n < 4, just scalar loop

.Lloop_vector:
    vmovdqu (%rsi,%rax,8), %ymm2      # load a[i..i+3]
    vmovdqa %ymm2, %ymm3
    # We need to do running vector prefix:
    # sum_vec = {s, s+a0, s+a0+a1, s+a0+a1+a2}
    # Step 1: add previous scalar sum to first element
    vpbroadcastq %xmm0, %ymm4         # broadcast scalar sum to all lanes
    vpaddq %ymm4, %ymm2, %ymm2       # add base sum to first element (and all — will fix)

    # Now compute prefix within the vector:
    vpsllvq %ymm5, %ymm2, %ymm2     # (placeholder - we'll revert to simpler approach)

    # Actually do a cleaner approach:
    # Load 4 numbers: a0,a1,a2,a3
    # Compute:
    # r0 = s + a0
    # r1 = r0 + a1
    # r2 = r1 + a2
    # r3 = r2 + a3
    # Then store r0..r3 and update s = r3

    # We'll recompute using scalar instructions within the vector friendly way:
    vmovq %xmm0, %r8                  # r8 = s (lower 64)
    mov (%rsi,%rax,8), %r9            # a0
    add %r8, %r9                      # r0 = s + a0
    mov %r9, (%rdx,%rax,8)            # out[0]

    mov 8(%rsi,%rax,8), %r10          # a1
    add %r9, %r10                     # r1
    mov %r10, 8(%rdx,%rax,8)          # out[1]

    mov 16(%rsi,%rax,8), %r11         # a2
    add %r10, %r11                    # r2
    mov %r11, 16(%rdx,%rax,8)         # out[2]

    mov 24(%rsi,%rax,8), %r12         # a3
    add %r11, %r12                    # r3
    mov %r12, 24(%rdx,%rax,8)         # out[3]

    vmovq %r12, %xmm0                 # update scalar sum = r3
    add $4, %rax
    dec %rcx
    jnz .Lloop_vector

.Lloop_scalar:
    # Handle remaining (0 to 3 elements)
    mov %rdi, %rcx
    and $3, %rcx
    jz .Ldone
.Lscalar:
    mov (%rsi,%rax,8), %r8
    add %r8, %xmm0                    # add in 64-bit (but we use vmovq transfer)
    vmovq %xmm0, %r9
    mov %r9, (%rdx,%rax,8)
    inc %rax
    dec %rcx
    jnz .Lscalar

.Ldone:
    vzeroupper
    ret
