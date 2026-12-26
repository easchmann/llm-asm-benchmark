.globl gesummv
.text

gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # Arguments:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    movq %rdi, %rbx        # rbx = n
    movq %rsi, %rbp        # rbp = A
    movq %rdx, %r12        # r12 = B
    movq %rcx, %r13        # r13 = tmp
    movq %r8, %r14         # r14 = x
    movq %r9, %r15         # r15 = y

    # We'll use r11 as loop counter for i
    xorq %r11, %r11        # i = 0

outer_loop:
    cmpq %rbx, %r11
    jge outer_done

    # Zero accumulators for tmp and y
    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %ymm9, %ymm9, %ymm9

    # Compute row offset = i * n
    movq %r11, %rax
    imulq %rbx, %rax       # rax = i * n
    shlq $3, %rax          # rax = i * n * 8 (bytes)

    # Row pointers
    movq %rbp, %rcx        # A_row
    addq %rax, %rcx
    movq %r12, %rdx        # B_row
    addq %rax, %rdx

    # Vector loop counter: j = 0 to (n/4)*4 - 1
    movq %rbx, %r8
    shrq $2, %r8
    shlq $2, %r8           # r8 = vector_end

    xorq %r9, %r9          # j = 0

vector_loop:
    cmpq %r8, %r9
    jge vector_done

    # Load x[j..j+3]
    vmovupd (%r14,%r9,8), %ymm3

    # Load A row chunk
    vmovupd (%rcx,%r9,8), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm0, %ymm8, %ymm8

    # Load B row chunk
    vmovupd (%rdx,%r9,8), %ymm1
    vmulpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm1, %ymm9, %ymm9

    addq $4, %r9
    jmp vector_loop

vector_done:
    # Horizontal reduction of ymm8 (tmp) and ymm9 (y)
    vextractf128 $1, %ymm8, %xmm0
    vaddpd %xmm0, %xmm8, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0   # xmm0 = tmp_i

    vextractf128 $1, %ymm9, %xmm2
    vaddpd %xmm2, %xmm9, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2   # xmm2 = y_i

    # Scalar tail (n % 4)
    movq %r8, %r9           # j = vector_end
    vmovq %xmm0, %xmm6      # tmp_i in xmm6
    vmovq %xmm2, %xmm7      # y_i in xmm7

tail_loop:
    cmpq %rbx, %r9
    jge tail_done

    # Load scalar values
    movsd (%r14,%r9,8), %xmm3
    movsd (%rcx,%r9,8), %xmm4
    movsd (%rdx,%r9,8), %xmm5

    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm6     # tmp_i += A[i,j]*x[j]
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm7     # y_i += B[i,j]*x[j]

    incq %r9
    jmp tail_loop

tail_done:
    # Store tmp[i]
    vmovq %xmm6, (%r13,%r11,8)
    
    # Compute y[i] = alpha * tmp_i + beta * y_i
    # xmm6 has tmp_i, xmm7 has y_i
    # alpha in xmm0, beta in xmm1 (but xmm0/xmm1 may be clobbered, need to re-read)
    vmovq %xmm6, %rax        # save tmp_i in rax
    mulsd %xmm0, %xmm6       # alpha * tmp_i
    mulsd %xmm1, %xmm7       # beta * y_i
    addsd %xmm7, %xmm6       # result
    vmovq %xmm6, (%r15,%r11,8)

    # Increment i
    incq %r11
    jmp outer_loop

outer_done:
    # Restore callee-saved registers
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
