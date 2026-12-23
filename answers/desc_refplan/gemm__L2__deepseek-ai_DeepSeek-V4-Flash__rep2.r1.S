.globl gemm
.text

gemm:
    # Save callee-saved register
    pushq %rbx

    # rdi = ni, rsi = nj, rdx = nk
    # rcx = C, r8 = A, r9 = B
    # xmm0 = alpha, xmm1 = beta

    # Compute nj & -4 (vector length multiple of 4)
    movq %rsi, %rbx
    andq $-4, %rbx

    # Broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5

    # Pre-compute row advance amounts (8*nj, 8*nk) into callee-saved regs
    # Use rbp for 8*nj, r12 for 8*nk — but r12 is callee-saved; we need to push it.
    pushq %rbp
    pushq %r12
    movq %rsi, %rbp
    shlq $3, %rbp        # rbp = 8*nj
    movq %rdx, %r12
    shlq $3, %r12        # r12 = 8*nk

    # Loop over rows of C
    # rdi remains ni as row counter
row_loop:
    # Scale C row by beta: vector part
    xorq %rax, %rax        # j = 0
    cmpq %rbx, %rax
    jge vector_scale_done
vector_scale:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl vector_scale
vector_scale_done:

    # Scalar tail for C row scaling
    cmpq %rsi, %rax
    jge scale_done
scalar_scale:
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl scalar_scale
scale_done:

    # k loop
    xorq %r11, %r11       # k = 0
    movq %r9, %r10        # r10 = B (row k=0)
k_loop:
    cmpq %rdx, %r11
    jge k_done

    # s = alpha * A[i][k]
    movsd (%r8,%r11,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vector part: j lanes
    xorq %rax, %rax
    cmpq %rbx, %rax
    jge vector_accum_done
vector_accum:
    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl vector_accum
vector_accum_done:

    # Scalar tail
    cmpq %rsi, %rax
    jge accum_done
scalar_accum:
    movsd (%rcx,%rax,8), %xmm3
    movsd (%r10,%rax,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl scalar_accum
accum_done:

    # Advance B row pointer by 8*nj
    addq %rbp, %r10
    # next k
    incq %r11
    jmp k_loop
k_done:

    # Move to next C row and next A row
    addq %rbp, %rcx
    addq %r12, %r8

    # decrement row count
    decq %rdi
    jnz row_loop

    # Epilogue
    vzeroupper
    popq %r12
    popq %rbp
    popq %rbx
    ret
