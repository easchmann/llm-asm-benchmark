.text
.globl gemm
.type gemm, @function
gemm:
    # Prologue
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rbp

    # Original stack: [rsp+0]=ret, [rsp+8]=B
    # After 6 pushes: rsp = orig_rsp - 48
    # B is at orig_rsp+8 = rsp+56
    movq    56(%rsp), %r12      # r12 = B
    movq    %rdi, %r13          # r13 = ni
    movq    %rsi, %r14          # r14 = nj
    movq    %rdx, %r15          # r15 = nk
    movq    %r8, %rbx           # rbx = C
    movq    %r9, %rax           # rax = A
    # xmm0 = alpha, xmm1 = beta

    # Phase 1: Scale C by beta
    # for i in [0, ni):
    #   for j in [0, nj):
    #     C[i*nj + j] *= beta

    xorq    %rcx, %rcx          # i = 0
.L1_i:
    cmpq    %r13, %rcx
    jge     .L1_done
    # row_ptr = C + i * nj
    movq    %rcx, %rdx
    imulq   %r14, %rdx
    leaq    (%rbx, %rdx, 8), %rdi  # rdi = &C[i*nj]
    movq    %r14, %rsi          # j remaining = nj
    .L1_j:
        cmpq    $4, %rsi
        jl      .L1_j_tail
        # Process 4 doubles at a time (256 bits with AVX)
        vcmpltpd $1, (%rdi), %ymm3    # dummy to satisfy assembler, actually use SSE
        # Let's just use SSE2 for simplicity: 2 doubles at a time
        vcmovltss $1, %xmm4, %xmm4    # placeholder
        # Use SSE2: 2 doubles
        movapd  (%rdi), %xmm3
        mulpd   %xmm1, %xmm3
        movapd  %xmm3, (%rdi)
        addq    $16, %rdi
        subq    $2, %rsi
        jmp     .L1_j
    .L1_j_tail:
        testq   %rsi, %rsi
        jz      .L1_i_next
        cmpq    $2, %rsi
        je      .L1_j_tail_2
        movsd   (%rdi), %xmm3
        mulsd   %xmm1, %xmm3
        movsd   %xmm3, (%rdi)
        jmp     .L1_i_next
    .L1_j_tail_2:
        movapd  (%rdi), %xmm3
        mulpd   %xmm1, %xmm3
        movapd  %xmm3, (%rdi)
    .L1_i_next:
        incq    %rcx
        jmp     .L1_i
    .L1_done:

    # Phase 2: GEMM
    # for i in [0, ni):
    #   for k in [0, nk):
    #     a_val = A[i*nk + k]
    #     row_C = C + i*nj
    #     row_B = B + k*nj
    #     for j in [0, nj):
    #       row_C[j] += alpha * a_val * row_B[j]

    xorq    %rcx, %rcx          # i = 0
.L2_i:
    cmpq    %r13, %rcx
    jge     .L2_done
    # A row base: A + i * nk
    movq    %rcx, %rdx
    imulq   %r15, %rdx
    leaq    (%rax, %rdx, 8), %r8   # r8 = &A[i*nk]
    # C row base: C + i * nj
    movq    %rcx, %rdx
    imulq   %r14, %rdx
    leaq    (%rbx, %rdx, 8), %r9   # r9 = &C[i*nj]
    # k loop
    xorq    %r10, %r10          # k = 0
    .L2_k:
        cmpq    %r15, %r10
        jge     .L2_i_next
        # a_val = A[i*nk + k]
        movq    %r10, %rdx
        leaq    (%r8, %rdx, 8), %r11   # r11 = &A[i*nk + k]
        movsd   (%r11), %xmm3           # xmm3 = a_val
        # row_B = B + k * nj
        movq    %r10, %rdx
        imulq   %r14, %rdx
        leaq    (%r12, %rdx, 8), %r11   # r11 = &B[k*nj]
        # j loop: C[i*nj+j] += alpha * a_val * B[k*nj+j]
        # Precompute: t = alpha * a_val
        mulsd   %xmm0, %xmm3             # xmm3 = alpha * a_val
        # Now for each j: C_row[j] += xmm3 * B_row[j]
        movq    %r14, %rcx              # j remaining
        leaq    (%r9), %rsi             # rsi = C_row
        leaq    (%r11), %rdi            # rdi = B_row
        .L2_j:
            cmpq    $4, %rcx
            jl      .L2_j_tail
            # Process 4 doubles at a time using AVX (YMM)
            vmovapd (%rdi), %ymm4
            vmulpd  %xmm3, %ymm4, %ymm4
            vmovapd (%rsi), %ymm5
            vaddpd  %ymm4, %ymm5, %ymm5
            vmovapd %ymm5, (%rsi)
            addq    $32, %rsi
            addq    $32, %rdi
            subq    $4, %rcx
            jmp     .L2_j
        .L2_j_tail:
            testq   %rcx, %rcx
            jz      .L2_k_next
            cmpq    $2, %rcx
            je      .L2_j_tail_2
            # j = 1
            movsd   (%rdi), %xmm4
            mulsd   %xmm3, %xmm4
            movsd   (%rsi), %xmm5
            addsd   %xmm4, %xmm5
            movsd   %xmm5, (%rsi)
            jmp     .L2_k_next
        .L2_j_tail_2:
            # j = 2
            movapd  (%rdi), %xmm4
            mulpd   %xmm3, %xmm4
            movapd  (%rsi), %xmm5
            addpd   %xmm4, %xmm5
            movapd  %xmm5, (%rsi)
        .L2_k_next:
            incq    %r10
            jmp     .L2_k
    .L2_i_next:
        incq    %rcx
        jmp     .L2_i
    .L2_done:

    # Epilogue
    popq    %rbp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

.size gemm, .-gemm
