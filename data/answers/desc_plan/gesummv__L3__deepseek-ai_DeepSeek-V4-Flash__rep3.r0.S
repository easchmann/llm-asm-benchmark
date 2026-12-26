.globl gesummv
.type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    # xmm0 = alpha, xmm1 = beta

    movq %rdi, %r12          # r12 = n
    movq %rdi, %r13          # r13 = n (for copy loop)
    movq %rdi, %r14          
    andq $3, %r14            # r14 = n % 4
    subq %r14, %r13          # r13 = n - (n % 4)   → vector bound
    movq %r13, %r14          # save vector bound in r14

    vmovapd %xmm0, %xmm2     # xmm2 = alpha
    vmovapd %xmm1, %xmm3     # xmm3 = beta

    # Outer loop over i = 0 .. n-1
    xorl %ebx, %ebx          # i = 0
    testq %r12, %r12
    jle .L_copy              # if n <= 0 (though n>=1), skip rows

.L_row_loop:
    # Compute base addresses for this row
    movq %rsi, %r10          # r10 = A
    movq %rdx, %r11          # r11 = B   (but we'll overwrite r11 with b_row? need separate)
    # Actually we need A_row and B_row separately:
    movq %rsi, %r10
    movq %rdx, %r11
    # We'll recompute each row start inside the loop; easier: compute row offset = i*n*8
    
    movq %rbx, %rcx          # temp use rcx? no, rcx currently tmp pointer
    # Let's preserve tmp pointer? We need it later. Keep in rsi? but we already used
	
    # Simplest: compute row offset = i * n * 8
    movq %rbx, %r13          # use r13 as scratch for row index
    imulq %r12, %r13         # r13 = i * n
    shlq $3, %r13            # r13 = i*n*8 (bytes)

    # A_row = A + offset
    movq %rsi, %r10
    addq %r13, %r10          # r10 = A + i*n*8
    # B_row = B + offset
    movq %rdx, %r11
    addq %r13, %r11          # r11 = B + i*n*8

    # Initialize accumulators for this row
    vxorpd %xmm4, %xmm4, %xmm4   # sumA = 0
    vxorpd %xmm5, %xmm5, %xmm5   # sumB = 0

    # Vector part if vector bound > 0
    xorl %r13d, %r13d        # j = 0
    cmpq $0, %r14
    je .L_remainder

.L_vector_loop:
    # Load 4 doubles from A, B, x
    vmovupd (%r10,%r13,8), %ymm6        # A[j..j+3]
    vmovupd (%r11,%r13,8), %ymm7        # B[j..j+3]
    vmovupd (%r8,%r13,8), %ymm8         # x[j..j+3]

    # Compute A part: ymm6 = A * x * alpha
    vmulpd %ymm8, %ymm6, %ymm6          # A * x
    vbroadcastsd %xmm2, %ymm9
    vmulpd %ymm9, %ymm6, %ymm6          # * alpha
    vaddpd %ymm6, %ymm4, %ymm4

    # Compute B part: ymm7 = B * x * beta
    vmulpd %ymm8, %ymm7, %ymm7          # B * x
    vbroadcastsd %xmm3, %ymm9
    vmulpd %ymm9, %ymm7, %ymm7          # * beta
    vaddpd %ymm7, %ymm5, %ymm5

    addq $4, %r13
    cmpq %r14, %r13
    jl .L_vector_loop

    # Reduce ymm4 and ymm5 to scalar
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4         # xmm4 = sumA

    vextractf128 $1, %ymm5, %xmm7
    vaddpd %xmm7, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5         # xmm5 = sumB

.L_remainder:
    # Scalar remainder from j = r14 .. n-1
    movq %r13, %r13          # r13 already = vector bound
    cmpq %r12, %r13
    jge .L_store_tmp

.L_scalar_loop:
    movsd (%r10,%r13,8), %xmm6          # A[i][j]
    movsd (%r11,%r13,8), %xmm7          # B[i][j]
    movsd (%r8,%r13,8), %xmm8           # x[j]

    mulsd %xmm8, %xmm6
    mulsd %xmm2, %xmm6                  # alpha*A*x[j]
    addsd %xmm6, %xmm4

    mulsd %xmm8, %xmm7
    mulsd %xmm3, %xmm7                  # beta*B*x[j]
    addsd %xmm7, %xmm5

    incq %r13
    cmpq %r12, %r13
    jl .L_scalar_loop

.L_store_tmp:
    addsd %xmm5, %xmm4                  # sumA + sumB
    # store to tmp[i]
    movq %rcx, %r13
    movq %rbx, %r10
    imulq $8, %r10
    movsd %xmm4, (%r13,%r10)            # tmp[i] = result

    # next row
    incq %rbx
    cmpq %r12, %rbx
    jl .L_row_loop

.L_copy:
    # Copy tmp → y for i = 0..n-1
    xorl %ebx, %ebx          # i = 0
    testq %r12, %r12
    jle .L_done

.L_copy_loop:
    movq %rcx, %r10
    movq %rbx, %r11
    imulq $8, %r11
    movsd (%r10,%r11), %xmm0
    movq %r9, %r10
    movsd %xmm0, (%r10,%r11)
    incq %rbx
    cmpq %r12, %rbx
    jl .L_copy_loop

.L_done:
    # Restore registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gesummv, .-gesummv
