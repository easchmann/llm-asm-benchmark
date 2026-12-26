    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save dimensions and pointers
    movq    %rdi, %r16        # ni
    movq    %rsi, %r17        # nj
    movq    %rdx, %r18        # nk
    movq    %rcx, %r19        # nl
    movq    48(%rsp), %r20    # tmp
    movq    56(%rsp), %r21    # A
    movq    64(%rsp), %r22    # B
    movq    72(%rsp), %r23    # C
    movq    80(%rsp), %r24    # D
    movsd   %r8,  %xmm0       # alpha
    movsd   %r9,  %xmm1       # beta

    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    testq   %r16, %r16
    jle     .Lp1_done

    xorq    %rax, %rax        # i = 0

.Lp1_i_loop:
    # rax = i
    movq    %rax, %rbx
    imulq   %r18, %rbx, %rbx  # rbx = i * nk
    lea     (%r21, %rbx, 8), %rbx   # rbx = A + i*nk*8

    movq    %rax, %r12
    imulq   %r17, %r12, %r12  # r12 = i * nj
    lea     (%r20, %r12, 8), %r12  # r12 = tmp + i*nj*8

    xorq    %rdi, %rdi        # j = 0
    cmpq    %r17, %rdi
    jge     .Lp1_next_i

.Lp1_j_loop:
    # Compute sum_k A_row[k] * B[k*nj + j]
    xorps   %xmm2, %xmm2
    xorq    %rsi, %rsi        # k = 0
    cmpq    %r18, %rsi
    jge     .Lp1_k_done

.Lp1_k_loop:
    movsd   (%rbx, %rsi, 8), %xmm3
    imulq   %r17, %rsi, %rdx
    addq    %rdi, %rdx
    movsd   (%r22, %rdx, 8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    incq    %rsi
    cmpq    %r18, %rsi
    jl      .Lp1_k_loop

.Lp1_k_done:
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%r12, %rdi, 8)

    incq    %rdi
    cmpq    %r17, %rdi
    jl      .Lp1_j_loop

.Lp1_next_i:
    incq    %rax
    cmpq    %r16, %rax
    jl      .Lp1_i_loop

.Lp1_done:
    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k*nl + j]
    testq   %r16, %r16
    jle     .Lp2_done

    xorq    %rax, %rax        # i = 0

.Lp2_i_loop:
    movq    %rax, %rbx
    imulq   %r17, %rbx, %rbx  # rbx = i * nj
    lea     (%r20, %rbx, 8), %rbx   # rbx = tmp + i*nj*8

    movq    %rax, %r12
    imulq   %r19, %r12, %r12  # r12 = i * nl
    lea     (%r24, %r12, 8), %r12  # r12 = D + i*nl*8

    xorq    %rdi, %rdi        # j = 0
    cmpq    %r19, %rdi
    jge     .Lp2_next_i

.Lp2_j_loop:
    # Load beta * D[i][j]
    movsd   (%r12, %rdi, 8), %xmm2
    mulsd   %xmm1, %xmm2      # xmm2 = beta * D[i][j]

    # Compute sum_k tmp_row[k] * C[k*nl + j]
    xorps   %xmm3, %xmm3
    xorq    %rsi, %rsi        # k = 0
    cmpq    %r17, %rsi
    jge     .Lp2_k_done

.Lp2_k_loop:
    movsd   (%rbx, %rsi, 8), %xmm4
    imulq   %r19, %rsi, %rdx
    addq    %rdi, %rdx
    movsd   (%r23, %rdx, 8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    incq    %rsi
    cmpq    %r17, %rsi
    jl      .Lp2_k_loop

.Lp2_k_done:
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r12, %rdi, 8)

    incq    %rdi
    cmpq    %r19, %rdi
    jl      .Lp2_j_loop

.Lp2_next_i:
    incq    %rax
    cmpq    %r16, %rax
    jl      .Lp2_i_loop

.Lp2_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size mm2, .-mm2
