    .globl mm2
    .type mm2, @function
    .text

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, [rbp+16]=B, [rbp+24]=C, [rbp+32]=D
    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %rcx, %r15          # r15 = nl
    movq    %r8,  %rbx          # rbx = tmp
    movq    %r9,  %r10          # r10 = A
    movq    16(%rbp), %r11     # r11 = B
    movq    24(%rbp), %r8      # r8  = C
    movq    32(%rbp), %r9      # r9  = D

    # ===== Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j] =====
    # A is ni x nk (row-major), B is nk x nj (row-major)
    xorl    %edi, %edi          # i = 0
.p1_i:
    cmpq    %rdi, %r12
    jge     .p2_start
    xorl    %esi, %esi          # j = 0
.p1_j:
    cmpq    %rsi, %r13
    jge     .p1_next_i

    # rax = &A[i][0] = A + i*nk*8
    movq    %rdi, %rax
    imulq   %r14, %rax
    shlq    $3, %rax
    addq    %r10, %rax

    # rcx = &B[0][j] = B + j*8
    leaq    (%r11, %rsi, 8), %rcx

    # Inner loop: accumulate dot product
    xorpd   %xmm2, %xmm2
    movq    %r14, %rdx          # k counter = nk
.p1_k:
    testq   %rdx, %rdx
    jz      .p1_kd
    movsd   (%rax), %xmm3       # xmm3 = A[i][k]
    mulsd   (%rcx), %xmm3       # xmm3 = A[i][k] * B[k][j]
    addsd   %xmm3, %xmm2        # sum += A[i][k] * B[k][j]
    addq    $8, %rax            # next A element
    leaq    (%rcx, %r13, 8), %rcx  # rcx += nj*8 (next B element)
    decq    %rdx
    jmp     .p1_k
.p1_kd:
    mulsd   %xmm0, %xmm2        # sum *= alpha

    # Store tmp[i][j]
    movq    %rdi, %rdx
    imulq   %r13, %rdx          # rdx = i * nj
    addq    %rsi, %rdx          # rdx = i*nj + j
    shlq    $3, %rdx            # byte offset
    addq    %rbx, %rdx          # rdx = &tmp[i][j]
    movsd   %xmm2, (%rdx)

    incq    %rsi
    jmp     .p1_j
.p1_next_i:
    incq    %rdi
    jmp     .p1_i

    # ===== Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j] =====
    # tmp is ni x nj, C is nj x nl, D is ni x nl
.p2_start:
    xorl    %edi, %edi          # i = 0
.p2_i:
    cmpq    %rdi, %r12
    jge     .done
    xorl    %esi, %esi          # j = 0
.p2_j:
    cmpq    %rsi, %r15
    jge     .p2_next_i

    # rax = &tmp[i][0] = tmp + i*nj*8
    movq    %rdi, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    addq    %rbx, %rax

    # rcx = &C[0][j] = C + j*8
    leaq    (%r8, %rsi, 8), %rcx

    # Inner loop: accumulate dot product
    xorpd   %xmm2, %xmm2
    movq    %r13, %rdx          # k counter = nj
.p2_k:
    testq   %rdx, %rdx
    jz      .p2_kd
    movsd   (%rax), %xmm3       # xmm3 = tmp[i][k]
    mulsd   (%rcx), %xmm3       # xmm3 = tmp[i][k] * C[k][j]
    addsd   %xmm3, %xmm2        # sum += tmp[i][k] * C[k][j]
    addq    $8, %rax            # next tmp element
    leaq    (%rcx, %r15, 8), %rcx  # rcx += nl*8 (next C element)
    decq    %rdx
    jmp     .p2_k
.p2_kd:
    # D[i][j] = beta * D[i][j] + sum
    movq    %rdi, %rdx
    imulq   %r15, %rdx          # rdx = i * nl
    addq    %rsi, %rdx          # rdx = i*nl + j
    shlq    $3, %rdx            # byte offset
    addq    %r9, %rdx           # rdx = &D[i][j]

    movsd   (%rdx), %xmm3
    mulsd   %xmm1, %xmm3        # xmm3 = beta * D[i][j]
    addsd   %xmm2, %xmm3        # xmm3 = beta * D[i][j] + sum
    movsd   %xmm3, (%rdx)

    incq    %rsi
    jmp     .p2_j
.p2_next_i:
    incq    %rdi
    jmp     .p2_i

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
