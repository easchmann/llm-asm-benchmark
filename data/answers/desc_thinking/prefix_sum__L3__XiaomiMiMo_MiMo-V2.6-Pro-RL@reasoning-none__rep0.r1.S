.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # Arguments:
    # %rdi = n
    # %rsi = a
    # %rdx = out

    movq %rdx, %r8         # r8 = out
    xorq %rcx, %rcx        # rcx = index i

    cmpq $8, %rdi
    jl .Lscalar_init

    # Initialize YMM prefix register (total sum from previous blocks)
    vpxor %ymm2, %ymm2, %ymm2 # ymm2 = 0 (global prefix sum)

.Lvector_loop:
    cmpq $8, %rdi
    jl .Lvec_to_scalar

    # Load 8 longs (64 bytes) from a[i] into ymm4
    vmovdqu (%rsi, %rcx, 8), %ymm4

    # Step 1: Add adjacent elements (shift right 8 bytes within 128-bit lanes)
    vpsrldq $8, %ymm4, %ymm5
    vpaddq %ymm4, %ymm5, %ymm4

    # Step 2: Add 2 positions back (shift right 16 bytes within 128-bit lanes)
    vpsrldq $16, %ymm4, %ymm5
    vpaddq %ymm4, %ymm5, %ymm4

    # Now each 128-bit lane contains prefix sums within that lane:
    #   low lane:  [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    #   high lane: [a4, a4+a5, a4+a5+a6, a4+a5+a6+a7]

    # Step 3: Propagate lane-1 sum (element 3) to the high lane
    vpermq $0xFF, %ymm4, %ymm5          # broadcast element 3 to all
    vextracti128 $1, %ymm4, %xmm6       # extract high lane
    vpaddq %xmm5, %xmm6, %xmm6          # add carry to each high-lane element
    vinserti128 $1, %xmm6, %ymm4, %ymm4 # put high lane back

    # Step 4: Add global prefix sum (sum of all previous elements)
    vpaddq %ymm2, %ymm4, %ymm4

    # Store result
    vmovdqu %ymm4, (%r8, %rcx, 8)

    # Step 5: Update global prefix sum (ymm2)
    vpermq $0xFF, %ymm4, %ymm2 # broadcast last element

    addq $8, %rcx
    subq $8, %rdi
    jmp .Lvector_loop

.Lvec_to_scalar:
    vmovq %xmm2, %rax      # rax = running total
    jmp .Lscalar_loop

.Lscalar_init:
    xorq %rax, %rax        # rax = 0 (running total)

.Lscalar_loop:
    testq %rdi, %rdi
    jz .Ldone

    movq (%rsi, %rcx, 8), %r9  # r9 = a[i]  (do NOT clobber rdi/rdx)
    addq %r9, %rax
    movq %rax, (%r8, %rcx, 8)

    addq $1, %rcx
    subq $1, %rdi
    jmp .Lscalar_loop

.Ldone:
    ret
