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
    subq    $80, %rsp

    # Local slots (from rbp):
    # -48(%rbp)  = alpha
    # -56(%rbp)  = beta
    # -64(%rbp)  = tmp
    # -72(%rbp)  = B
    # -80(%rbp)  = C
    # -88(%rbp)  = D
    # -96(%rbp)  = nj*8
    # -104(%rbp) = nl*8
    # -112(%rbp) = nk*8

    movsd   %xmm0, -48(%rbp)
    movsd   %xmm1, -56(%rbp)

    movq    %rdi, %r12            # ni
    movq    %rsi, %r13            # nj
    movq    %rdx, %r14            # nk
    movq    %rcx, %r15            # nl

    # Load pointer args from stack: [rbp+8]=tmp, [rbp+16]=A, [rbp+24]=B, [rbp+32]=C, [rbp+40]=D
    movq    8(%rbp), %rax
    movq    %rax, -64(%rbp)       # tmp
    movq    16(%rbp), %rbx        # A
    movq    24(%rbp), %rax
    movq    %rax, -72(%rbp)       # B
    movq    32(%rbp), %rax
    movq    %rax, -80(%rbp)       # C
    movq    40(%rbp), %rax
    movq    %rax, -88(%rbp)       # D

    # Precompute strides
    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, -96(%rbp)       # nj*8

    movq    %r15, %rax
    salq    $3, %rax
    movq    %rax, -104(%rbp)      # nl*8

    movq    %r14, %rax
    salq    $3, %rax
    movq    %rax, -112(%rbp)      # nk*8

    # ==========================================================
    # STEP 1: tmp[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    #   A: ni x nk row-major, B: nk x nj row-major, tmp: ni x nj row-major
    # ==========================================================
    xorq    %rcx, %rcx            # i = 0
.L1_i:
    cmpq    %r12, %rcx
    jge     .L1_done

    # A row base = A + i*nk*8
    movq    -112(%rbp), %rax
    imulq   %rcx, %rax
    addq    %rbx, %rax            # rax = A row pointer

    # tmp row base = tmp + i*nj*8
    movq    -64(%rbp), %rdi
    movq    -96(%rbp), %rsi
    imulq   %rcx, %rsi
    addq    %rdi, %rsi            # rsi = tmp row base

    xorq    %rdx, %rdx            # j = 0
.L1_j:
    cmpq    %r13, %rdx
    jge     .L1_next_i

    # B column base = B + j*8
    movq    -72(%rbp), %r8
    leaq    (, %rdx, 8), %r9
    addq    %r8, %r9              # r9 = &B[0][j]

    # Inner loop over k
    movq    %r14, %r10            # countdown = nk
    pxor    %xmm0, %xmm0          # sum = 0.0
.L1_k:
    movsd   (%rax), %xmm1         # A[i][k]
    mulsd   (%r9), %xmm1          # A[i][k] * B[k][j]
    addsd   %xmm1, %xmm0
    addq    $8, %rax              # advance A row ptr
    addq    -96(%rbp), %r9        # advance B col ptr (+= nj*8)
    decq    %r10
    jne     .L1_k

    # Store tmp[i][j]
    leaq    (, %rdx, 8), %r10
    addq    %rsi, %r10            # &tmp[i*nj + j]
    movsd   %xmm0, (%r10)

    incq    %rdx
    jmp     .L1_j
.L1_next_i:
    incq    %rcx
    jmp     .L1_i
.L1_done:

    # ==========================================================
    # STEP 2: D[i][j] = alpha * (sum_p tmp[i][p]*C[p][j]) + beta * D[i][j]
    #   tmp: ni x nj, C: nj x nl, D: ni x nl (all row-major)
    # ==========================================================
    xorq    %rcx, %rcx            # i = 0
.L2_i:
    cmpq    %r12, %rcx
    jge     .L2_done

    # tmp row base = tmp + i*nj*8
    movq    -64(%rbp), %rdi
    movq    -96(%rbp), %rsi
    imulq   %rcx, %rsi
    addq    %rdi, %rsi            # rsi = tmp row base

    # D row base = D + i*nl*8
    movq    -88(%rbp), %rdi
    movq    -104(%rbp), %rax
    imulq   %rcx, %rax
    addq    %rdi, %rax            # rax = D row base

    xorq    %rdx, %rdx            # j = 0
.L2_j:
    cmpq    %r15, %rdx
    jge     .L2_next_i

    # C column base = C + j*8
    movq    -80(%rbp), %r8
    leaq    (, %rdx, 8), %r9
    addq    %r8, %r9              # r9 = &C[0][j]

    # Inner loop over p
    movq    %r13, %r10            # countdown = nj
    pxor    %xmm0, %xmm0          # sum = 0.0
    movq    %rsi, %r11            # r11 = tmp row ptr
.L2_p:
    movsd   (%r11), %xmm1         # tmp[i][p]
    mulsd   (%r9), %xmm1          # tmp[i][p] * C[p][j]
    addsd   %xmm1, %xmm0
    addq    $8, %r11              # advance tmp row ptr
    addq    -104(%rbp), %r9       # advance C col ptr (+= nl*8)
    decq    %r10
    jne     .L2_p

    # D[i][j] = alpha * sum + beta * D[i][j]
    leaq    (, %rdx, 8), %r10
    addq    %rax, %r10            # r10 = &D[i*nl + j]
    movsd   -48(%rbp), %xmm1      # alpha
    mulsd   %xmm0, %xmm1          # alpha * sum
    movsd   -56(%rbp), %xmm2      # beta
    mulsd   (%r10), %xmm2         # beta * D[i][j]
    addsd   %xmm2, %xmm1          # alpha*sum + beta*D
    movsd   %xmm1, (%r10)         # store result

    incq    %rdx
    jmp     .L2_j
.L2_next_i:
    incq    %rcx
    jmp     .L2_i
.L2_done:

    # Epilogue
    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
