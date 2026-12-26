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
    subq    $64, %rsp

    # Arguments (System V AMD64 ABI):
    # %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl
    # %xmm0=alpha, %xmm1=beta
    # %r8=tmp, %r9=A
    # [rbp+8]=B, [rbp+16]=C, [rbp+24]=D

    movsd   %xmm0, -48(%rbp)      # alpha
    movsd   %xmm1, -56(%rbp)      # beta

    movq    %rdi, %r12            # ni
    movq    %rsi, %r13            # nj
    movq    %rdx, %r14            # nk
    movq    %rcx, %r15            # nl

    movq    %r8,  -64(%rbp)       # tmp
    movq    %r9,  -72(%rbp)       # A
    movq    8(%rbp), %rax
    movq    %rax, -80(%rbp)       # B
    movq    16(%rbp), %rax
    movq    %rax, -88(%rbp)       # C
    movq    24(%rbp), %rax
    movq    %rax, -96(%rbp)       # D

    # ==========================================================
    # STEP 1: tmp[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # ==========================================================
    xorq    %rcx, %rcx           # i = 0
.L1_i:
    cmpq    %r12, %rcx
    jge     .L1_done

    # A row base = A + i * nk (in elements)
    movq    %r14, %rax
    imulq   %rcx, %rax
    movq    -72(%rbp), %rdi
    addq    %rax, %rdi           # rdi = &A[i][0]

    # tmp row base = tmp + i * nj (in elements)
    movq    %r13, %rax
    imulq   %rcx, %rax
    movq    -64(%rbp), %rsi
    addq    %rax, %rsi           # rsi = &tmp[i][0]

    xorq    %rdx, %rdx           # j = 0
.L1_j:
    cmpq    %r13, %rdx
    jge     .L1_next_i

    # B column base = &B[0][j] = B + j
    movq    -80(%rbp), %r8
    leaq    (, %rdx, 8), %r9
    addq    %r8, %r9             # r9 = &B[0][j]

    # B row stride = nj * 8
    movq    %r13, %r11
    salq    $3, %r11

    # Inner loop over k
    movq    %r14, %r10           # k counter
    pxor    %xmm0, %xmm0
.L1_k:
    movsd   (%rdi), %xmm1        # A[i][k]
    mulsd   (%r9), %xmm1         # A[i][k] * B[k][j]
    addsd   %xmm1, %xmm0
    addq    $8, %rdi
    addq    %r11, %r9            # advance to next row of B
    decq    %r10
    jne     .L1_k

    # Store tmp[i][j]
    movq    %rdx, %r10
    salq    $3, %r10
    addq    %rsi, %r10
    movsd   %xmm0, (%r10)

    incq    %rdx
    jmp     .L1_j
.L1_next_i:
    incq    %rcx
    jmp     .L1_i
.L1_done:

    # ==========================================================
    # STEP 2: D[i][j] = alpha*(sum_p tmp[i][p]*C[p][j]) + beta*D[i][j]
    # ==========================================================
    xorq    %rcx, %rcx           # i = 0
.L2_i:
    cmpq    %r12, %rcx
    jge     .L2_done

    # tmp row base = tmp + i * nj
    movq    %r13, %rax
    imulq   %rcx, %rax
    movq    -64(%rbp), %rdi
    addq    %rax, %rdi           # rdi = &tmp[i][0]

    # D row base = D + i * nl
    movq    %r15, %rax
    imulq   %rcx, %rax
    movq    -96(%rbp), %rsi
    addq    %rax, %rsi           # rsi = &D[i][0]

    xorq    %rdx, %rdx           # j = 0
.L2_j:
    cmpq    %r15, %rdx
    jge     .L2_next_i

    # C column base = &C[0][j] = C + j
    movq    -88(%rbp), %r8
    leaq    (, %rdx, 8), %r9
    addq    %r8, %r9             # r9 = &C[0][j]

    # C row stride = nl * 8
    movq    %r15, %r11
    salq    $3, %r11

    # Inner loop over p  (use %rax as tmp pointer - safe, not needed after)
    movq    %r13, %r10           # p counter = nj
    movq    %rdi, %rax           # rax = &tmp[i][0] (scratch)
    pxor    %xmm0, %xmm0
.L2_p:
    movsd   (%rax), %xmm1        # tmp[i][p]
    mulsd   (%r9), %xmm1         # tmp[i][p] * C[p][j]
    addsd   %xmm1, %xmm0
    addq    $8, %rax
    addq    %r11, %r9            # advance to next row of C
    decq    %r10
    jne     .L2_p

    # D[i][j] = alpha * sum + beta * D[i][j]
    movq    %rdx, %r10
    salq    $3, %r10
    addq    %rsi, %r10           # r10 = &D[i][j]

    movsd   -48(%rbp), %xmm1     # alpha
    mulsd   %xmm0, %xmm1         # alpha * sum
    movsd   -56(%rbp), %xmm2     # beta
    movsd   (%r10), %xmm3        # D[i][j]
    mulsd   %xmm3, %xmm2         # beta * D[i][j]
    addsd   %xmm2, %xmm1         # alpha*sum + beta*D
    movsd   %xmm1, (%r10)

    incq    %rdx
    jmp     .L2_j
.L2_next_i:
    incq    %rcx
    jmp     .L2_i
.L2_done:

    # Epilogue
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
