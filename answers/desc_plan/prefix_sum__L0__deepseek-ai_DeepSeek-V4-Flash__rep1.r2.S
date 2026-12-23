.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13

    # rdi = n, rsi = a, rdx = out
    # rbx will hold running sum (start at 0)
    xorl %ebx, %ebx

    # Compute vector_count = n / 4, remainder = n % 4
    movq %rdi, %rcx           # rcx = n
    shrq $2, %rcx             # rcx = n/4 (vector count)
    movq %rdi, %r8            # r8 = n
    andq $3, %r8              # r8 = n%4 (remainder)

    # If vector_count == 0, jump to scalar loop
    testq %rcx, %rcx
    jz .Lscalar_start

    # Prepare pointers for vector loop
    movq %rsi, %r9            # r9 = a
    movq %rdx, %r10           # r10 = out
    xorl %ebp, %ebp           # rbp = vector iteration index (0..vector_count-1)

.Lvector_loop:
    # Load 4 longs from a[4*i] into ymm0
    movq %rbp, %r11           # r11 = i
    shlq $2, %r11             # r11 = 4*i (element offset)
    vmovdqu (%r9,%r11,8), %ymm0   # load 4 longs

    # Compute prefix sums within group using horizontal adds
    # First, add adjacent pairs: [v0+v1, v0+v1, v2+v3, v2+v3]
    vperm2i128 $0x20, %ymm0, %ymm0, %ymm1  # ymm1 = [v0, v1, v0, v1] (low, low)
    vperm2i128 $0x31, %ymm0, %ymm0, %ymm2  # ymm2 = [v0, v1, v2, v3] (low, high)
    # Actually let's use a cleaner approach with vpslldq/vpsrldq
    # Move everything to lower lane for computation

    # Extract lower and upper halves
    vextracti128 $0, %ymm0, %xmm1      # xmm1 = [v0, v1]
    vextracti128 $1, %ymm0, %xmm2      # xmm2 = [v2, v3]

    # Compute prefix sums in lower half: [v0, v0+v1]
    vmovdqa %xmm1, %xmm3
    vpslldq $8, %xmm3, %xmm3           # xmm3 = [0, v0]
    vpaddq %xmm3, %xmm1, %xmm4         # xmm4 = [v0, v0+v1]

    # Compute prefix sums in upper half: [v2, v2+v3]
    vmovdqa %xmm2, %xmm3
    vpslldq $8, %xmm3, %xmm3           # xmm3 = [0, v2]
    vpaddq %xmm3, %xmm2, %xmm5         # xmm5 = [v2, v2+v3]

    # Now add lower half total to upper half prefix sums
    vmovdqa %xmm4, %xmm3
    vpsrldq $8, %xmm3, %xmm3           # xmm3 = [0, v0+v1]  (high 64-bit of xmm4)
    vpshufd $0xfd, %xmm3, %xmm3        # broadcast high qword -> xmm3 = [v0+v1, v0+v1]
    vpaddq %xmm3, %xmm5, %xmm5         # xmm5 = [v2+v0+v1, v2+v3+v0+v1]

    # Combine into full ymm0: [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]
    vinserti128 $1, %xmm5, %ymm4, %ymm0   # ymm0 = [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]

    # Add scalar running sum (rbx) to all lanes
    vmovq %rbx, %xmm2
    vpbroadcastq %xmm2, %ymm2
    vpaddq %ymm2, %ymm0, %ymm0

    # Store result to out[4*i .. 4*i+3]
    vmovdqu %ymm0, (%r10,%r11,8)

    # Update scalar running sum: add last element of group (which is group total)
    vextracti128 $1, %ymm0, %xmm3
    vpextrq $1, %xmm3, %r12
    addq %r12, %rbx

    # Increment vector loop counter
    incq %rbp
    decq %rcx
    jnz .Lvector_loop

    # Scalar remainder loop
.Lscalar_start:
    testq %r8, %r8
    jz .Ldone

    movq %rdi, %rcx
    andq $-4, %rcx            # rcx = 4*(n/4) = base element index
    xorl %r12d, %r12d         # r12 = loop index for remainder

.Lscalar_loop:
    leaq (%rcx,%r12), %r13
    movq (%rsi,%r13,8), %rax   # load a[index]
    addq %rax, %rbx            # s += a[index]
    movq %rbx, (%rdx,%r13,8)   # out[index] = s
    incq %r12
    decq %r8
    jnz .Lscalar_loop

.Ldone:
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size prefix_sum, .-prefix_sum
