.text
    .globl syrk
    .type syrk, @function

syrk:
    # System V calling convention:
    #   rdi = n
    #   rsi = m
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rdx = C
    #   rcx = A

    pushq %rbp
    movq  %rsp, %rbp

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # ---------- Setup ----------
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = m

    # Keep pointers
    movq %rdx, %r14          # r14 = C
    movq %rcx, %r15          # r15 = A

    # Broadcast alpha and beta to ymm registers for vector operations
    vbroadcastsd %xmm0, %ymm8   # ymm8 = alpha
    vbroadcastsd %xmm1, %ymm9   # ymm9 = beta

    # Outer loop over i = 0 .. n-1
    xorq %r8, %r8            # r8 = i
outer_loop:
    cmpq %r12, %r8
    jge  .done

    # Inner loop over j = 0 .. i (lower triangle including diagonal)
    xorq %r9, %r9            # r9 = j
inner_loop:
    cmpq %r8, %r9
    jg   .next_i

    # Compute index for C[i][j]: i*n + j
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    leaq (%r14,%rax,8), %r10  # r10 = &C[i][j]

    # Dot product: sum_k A[i][k] * A[j][k], for k=0..m-1
    vxorpd %ymm11, %ymm11, %ymm11   # sum = 0

    # Pointer A[i] and A[j]
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r11        # r11 = &A[i][0]
    movq %r9, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rbx        # rbx = &A[j][0]

    # Loop over k in steps of 4 (m >= 1)
    xorq %rdi, %rdi          # k = 0 (use rdi as scratch, we've saved n already)
dot_loop:
    cmpq %r13, %rdi
    jge  dot_done

    # Load 4 doubles from A[i] and A[j]
    vmovupd (%r11,%rdi,8), %ymm12   # a_row_i
    vmovupd (%rbx,%rdi,8), %ymm13   # a_row_j
    vmulpd %ymm12, %ymm13, %ymm14
    vaddpd %ymm14, %ymm11, %ymm11
    addq $4, %rdi
    jmp dot_loop

dot_done:
    # Horizontal sum of ymm11 into scalar
    # First extract the two 128-bit halves
    vextractf128 $1, %ymm11, %xmm12   # xmm12 = high half
    vaddpd %xmm12, %xmm11, %xmm13     # xmm13 = low + high (4 doubles summed into 2)
    vhaddpd %xmm13, %xmm13, %xmm14    # xmm14 = two sums added into adjacent lanes
    # Now xmm14[0] contains the first sum, xmm14[1] contains the second
    vmovapd %xmm14, %xmm15
    # Add the two lanes
    vshufpd $1, %xmm14, %xmm14, %xmm15  # swap lanes
    vaddsd %xmm15, %xmm14, %xmm14       # xmm14[0] = dot product

    # Now compute: C[i][j] = alpha * dot + beta * C_old[i][j]
    vmovsd (%r10), %xmm15     # load old C value (scalar)
    # Scalar operations: alpha * dot
    vmulsd %xmm14, %xmm0, %xmm14   # alpha * dot
    vmulsd %xmm15, %xmm1, %xmm15   # beta * old
    vaddsd %xmm14, %xmm15, %xmm14
    vmovsd %xmm14, (%r10)          # store result

    incq %r9
    jmp inner_loop

.next_i:
    incq %r8
    jmp outer_loop

.done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size syrk, .-syrk
