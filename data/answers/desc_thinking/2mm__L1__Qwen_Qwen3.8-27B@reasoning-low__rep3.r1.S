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
    pushq   %r10
    pushq   %r11
    subq    $32, %rsp

    # Arguments (System V ABI):
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, [rbp+16]=B, [rbp+24]=C, [rbp+32]=D
    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk
    movq    %rcx, %r15      # r15 = nl
    movq    %r8,  %rbx      # rbx = tmp
    movq    %r9,  %r10      # r10 = A
    movq    16(%rbp), %r11  # r11 = B
    movq    24(%rbp), %r8   # r8  = C
    movq    32(%rbp), %r9   # r9  = D

    # Precompute row strides (in bytes) and store on stack
    # (%rsp)   = B row stride = nj * 8
    # 8(%rsp)  = C row stride = nl * 8
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, (%rsp)

    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, 8(%rsp)

    # ===== Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j] =====
    # A is ni x nk, B is nk x nj
    # i: 0..ni-1, j: 0..nj-1, k: 0..nk-1
    xorl    %edi, %edi
.Lp1_i:
    cmpq    %r12, %rdi
    jge     .Lp2_start
    xorl    %esi, %esi
.Lp1_j:
    cmpq    %r13, %rsi
    jge     .Lp1_iend

    # ptrA = A + i*nk*8  (points to A[i][0])
    movq    %rdi, %rax
    imulq   %r14, %rax
    shlq    $3, %rax
    addq    %r10, %rax

    # ptrB = B + j*8  (points to B[0][j])
    leaq    (%r11, %rsi, 8), %rcx

    # Accumulate dot product over k
    xorpd   %xmm2, %xmm2
    movq    %r14, %rdx            # k counter = nk
.Lp1_k:
    testq   %rdx, %rdx
    jz      .Lp1_kend
    movsd   (%rax), %xmm3         # xmm3 = A[i][k]
    mulsd   (%rcx), %xmm3         # xmm3 = A[i][k] * B[k][j]
    addsd   %xmm3, %xmm2          # sum += A[i][k] * B[k][j]
    addq    $8, %rax              # ptrA += 8 (next column of A)
    addq    (%rsp), %rcx          # ptrB += nj*8 (next row of B)
    decq    %rdx
    jmp     .Lp1_k
.Lp1_kend:
    mulsd   %xmm0, %xmm2          # sum *= alpha

    # Store tmp[i][j] at tmp + (i*nj + j)*8
    movq    %rdi, %rdx
    imulq   %r13, %rdx
    addq    %rsi, %rdx
    shlq    $3, %rdx
    addq    %rbx, %rdx
    movsd   %xmm2, (%rdx)

    incq    %rsi
    jmp     .Lp1_j
.Lp1_iend:
    incq    %rdi
    jmp     .Lp1_i

    # ===== Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j] =====
    # tmp is ni x nj, C is nj x nl, D is ni x nl
    # i: 0..ni-1, j: 0..nl-1, k: 0..nj-1
.Lp2_start:
    xorl    %edi, %edi
.Lp2_i:
    cmpq    %r12, %rdi
    jge     .Ldone
    xorl    %esi, %esi
.Lp2_j:
    cmpq    %r15, %rsi
    jge     .Lp2_iend

    # ptrTmp = tmp + i*nj*8  (points to tmp[i][0])
    movq    %rdi, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    addq    %rbx, %rax

    # ptrC = C + j*8  (points to C[0][j])
    leaq    (%r8, %rsi, 8), %rcx

    # Accumulate dot product over k
    xorpd   %xmm2, %xmm2
    movq    %r13, %rdx            # k counter = nj
.Lp2_k:
    testq   %rdx, %rdx
    jz      .Lp2_kend
    movsd   (%rax), %xmm3         # xmm3 = tmp[i][k]
    mulsd   (%rcx), %xmm3         # xmm3 = tmp[i][k] * C[k][j]
    addsd   %xmm3, %xmm2          # sum += tmp[i][k] * C[k][j]
    addq    $8, %rax              # ptrTmp += 8 (next column of tmp)
    addq    8(%rsp), %rcx         # ptrC += nl*8 (next row of C)
    decq    %rdx
    jmp     .Lp2_k
.Lp2_kend:

    # D[i][j] = beta * D[i][j] + sum
    movq    %rdi, %rdx
    imulq   %r15, %rdx
    addq    %rsi, %rdx
    shlq    $3, %rdx
    addq    %r9, %rdx

    movsd   (%rdx), %xmm3         # xmm3 = D[i][j]
    mulsd   %xmm1, %xmm3          # xmm3 = beta * D[i][j]
    addsd   %xmm2, %xmm3          # xmm3 = beta * D[i][j] + sum
    movsd   %xmm3, (%rdx)

    incq    %rsi
    jmp     .Lp2_j
.Lp2_iend:
    incq    %rdi
    jmp     .Lp2_i

.Ldone:
    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
