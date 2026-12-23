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

    xorq %r10, %r10        # i = 0

outer_loop:
    cmpq %rbx, %r10
    jge outer_done

    # Zero accumulators for tmp and y
    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %ymm9, %ymm9, %ymm9

    # Compute row offset = i * n
    movq %r10, %rax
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
    vaddsd %xmm1, %xmm0, %xmm0
    vmovq %xmm0, %rax       # tmp_i in rax (double bits)

    vextractf128 $1, %ymm9, %xmm1
    vaddpd %xmm1, %ymm9, %xmm1
    vpermilpd $1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovq %xmm1, %r11       # y_i in r11 (double bits)

    # Scalar tail (n % 4) 
    movq %r8, %r9           # j = vector_end
tail_loop:
    cmpq %rbx, %r9
    jge tail_done

    # Load scalar values
    movsd (%r14,%r9,8), %xmm3
    movsd (%rcx,%r9,8), %xmm4
    movsd (%rdx,%r9,8), %xmm5

    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm0     # tmp_i += A[i,j]*x[j]
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm1     # y_i += B[i,j]*x[j]

    incq %r9
    jmp tail_loop

tail_done:
    # tmp[i] = tmp_i
    movq %rax, (%r13,%r10,8)

    # Compute y[i] = alpha * tmp_i + beta * y_i
    # xmm0 already holds tmp_i, xmm1 holds y_i
    mulsd %xmm0, %xmm0     # alpha * tmp_i (alpha in xmm0)
    mulsd %xmm1, %xmm1     # beta * y_i (beta in xmm1)
    addsd %xmm1, %xmm0     # result
    movsd %xmm0, (%r15,%r10,8)

    # Increment i
    incq %r10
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
