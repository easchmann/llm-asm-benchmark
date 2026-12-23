    .text
    .globl mm2
    .type mm2, @function
    .p2align 4

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    # Save floating-point arguments
    movsd   %xmm0, -48(%rbp)      # alpha
    movsd   %xmm1, -56(%rbp)      # beta

    # Save integer arguments to callee-saved registers
    movq    %rdi, %r12            # ni
    movq    %rsi, %r13            # nj
    movq    %rdx, %r14            # nk
    movq    %rcx, %r15            # nl

    # Load B pointer from stack argument
    movq    8(%rbp), %rbx         # B

    # Precompute byte strides
    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, -64(%rbp)       # nj*8  (B column stride)

    movq    %r15, %rax
    salq    $3, %rax
    movq    %rax, -72(%rbp)       # nl*8  (C column stride)

    # ==========================================================
    # STEP 1: tmp[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    #   A: ni x nk, B: nk x nj, tmp: ni x nj (all row-major)
    # ==========================================================
    xorq    %rcx, %rcx            # i = 0
.L1_i:
    cmpq    %r12, %rcx
    jge     .L1_done

    # A row base = A + i*nk*8
    movq    %r14, %rax
    salq    $3, %rax              # nk*8
    imulq   %rcx, %rax            # i*nk*8
    addq    %r9, %rax             # A + i*nk*8

    # tmp row base = tmp + i*nj*8
    movq    %r13, %rdi
    salq    $3, %rdi              # nj*8
    imulq   %rcx, %rdi            # i*nj*8
    addq    %r8, %rdi             # tmp + i*nj*8

    xorq    %rdx, %rdx            # j = 0
.L1_j:
    cmpq    %r13, %rdx
    jge     .L1_next_i

    # B column base = B + j*8
    leaq    (, %rdx, 8), %rsi
    addq    %rbx, %rsi            # B + j*8

    # --- inner loop over k ---
    movq    %rax, %r10            # r10 = A row pointer (current element)
    xorq    %r11, %r11            # k = 0
    pxor    %xmm0, %xmm0          # sum = 0.0
.L1_k:
    movsd   (%r10), %xmm1         # xmm1 = A[i][k]
    mulsd   (%rsi), %xmm1         # xmm1 = A[i][k] * B[k][j]
    addsd   %xmm1, %xmm0          # sum += A[i][k] * B[k][j]
    addq    $8, %r10              # A ptr += 8
    addq    -64(%rbp), %rsi       # B ptr += nj*8
    incq    %r11
    cmpq    %r14, %r11
    jne     .L1_k

    # Store result: tmp[i*nj + j]
    leaq    (, %rdx, 8), %rax
    addq    %rdi, %rax            # &tmp[i*nj + j]
    movsd   %xmm0, (%rax)

    incq    %rdx
    jmp     .L1_j
.L1_next_i:
    incq    %rcx
    jmp     .L1_i
.L1_done:

    # ==========================================================
    # STEP 2: D[i][j] = alpha*(sum_p tmp[i][p]*C[p][j]) + beta*D[i][j]
    #   tmp: ni x nj, C: nj x nl, D: ni x nl (all row-major)
    # ==========================================================
    movq    16(%rbp), %r10        # C pointer
    movq    24(%rbp), %r11        # D pointer

    xorq    %rcx, %rcx            # i = 0
.L2_i:
    cmpq    %r12, %rcx
    jge     .L2_done

    # tmp row base = tmp + i*nj*8
    movq    %r13, %rax
    salq    $3, %rax              # nj*8
    imulq   %rcx, %rax            # i*nj*8
    addq    %r8, %rax             # tmp + i*nj*8

    # D row base = D + i*nl*8
    movq    %r15, %rdi
    salq    $3, %rdi              # nl*8
    imulq   %rcx, %rdi            # i*nl*8
    addq    %r11, %rdi            # D + i*nl*8

    xorq    %rdx, %rdx            # j = 0
.L2_j:
    cmpq    %r15, %rdx
    jge     .L2_next_i

    # C column base = C + j*8
    leaq    (, %rdx, 8), %rsi
    addq    %r10, %rsi            # C + j*8

    # --- inner loop over p ---
    movq    %rax, %r14            # r14 = tmp row pointer (current element)
    xorq    %rax, %rax            # p = 0
    pxor    %xmm0, %xmm0          # sum = 0.0
.L2_p:
    movsd   (%r14), %xmm1         # xmm1 = tmp[i][p]
    mulsd   (%rsi), %xmm1         # xmm1 = tmp[i][p] * C[p][j]
    addsd   %xmm1, %xmm0          # sum += tmp[i][p] * C[p][j]
    addq    $8, %r14              # tmp ptr += 8
    addq    -72(%rbp), %rsi       # C ptr += nl*8
    incq    %rax
    cmpq    %r13, %rax
    jne     .L2_p

    # D[i][j] = alpha * sum + beta * D[i][j]
    leaq    (, %rdx, 8), %rax
    addq    %rdi, %rax            # &D[i*nl + j]
    movsd   -48(%rbp), %xmm1      # alpha
    mulsd   %xmm0, %xmm1          # alpha * sum
    movsd   -56(%rbp), %xmm2      # beta
    mulsd   (%rax), %xmm2         # beta * D[i][j]
    addsd   %xmm2, %xmm1          # alpha*sum + beta*D[i][j]
    movsd   %xmm1, (%rax)         # D[i][j] = result

    incq    %rdx
    jmp     .L2_j
.L2_next_i:
    incq    %rcx
    jmp     .L2_i
.L2_done:

    # Epilogue: restore stack frame
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
