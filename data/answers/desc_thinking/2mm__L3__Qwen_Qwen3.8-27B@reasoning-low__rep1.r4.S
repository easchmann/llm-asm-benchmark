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
    pushq   %r8
    pushq   %r9
    subq    $96, %rsp

    # Arguments (System V AMD64 ABI):
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # %xmm0 = alpha, %xmm1 = beta
    # %r8 = tmp, %r9 = A
    # [rbp+8] = B, [rbp+16] = C, [rbp+24] = D

    # Store locals in the 96-byte local area (rbp-64 through rbp-152)
    movsd   %xmm0, -64(%rbp)     # alpha
    movsd   %xmm1, -72(%rbp)     # beta

    movq    %rdi, %r12           # ni
    movq    %rsi, %r13           # nj
    movq    %rdx, %r14           # nk
    movq    %rcx, %r15           # nl

    movq    %r8,  -80(%rbp)      # tmp
    movq    %r9,  -88(%rbp)      # A
    movq    8(%rbp), %rax
    movq    %rax, -96(%rbp)      # B
    movq    16(%rbp), %rax
    movq    %rax, -104(%rbp)     # C
    movq    24(%rbp), %rax
    movq    %rax, -112(%rbp)     # D

    # Precompute strides (bytes per row)
    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, -120(%rbp)     # nj*8

    movq    %r15, %rax
    salq    $3, %rax
    movq    %rax, -128(%rbp)     # nl*8

    movq    %r14, %rax
    salq    $3, %rax
    movq    %rax, -136(%rbp)     # nk*8

    # ==========================================================
    # STEP 1: tmp[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # ==========================================================
    xorq    %rcx, %rcx           # i = 0
.L1_i:
    cmpq    %r12, %rcx
    jge     .L1_done

    # A row base = &A[i][0]
    movq    -136(%rbp), %rax
    imulq   %rcx, %rax
    addq    -88(%rbp), %rax      # rax = &A[i][0]

    # tmp row base = &tmp[i][0]
    movq    -80(%rbp), %rdi
    movq    -120(%rbp), %rsi
    imulq   %rcx, %rsi
    addq    %rdi, %rsi           # rsi = &tmp[i][0]

    xorq    %rdx, %rdx           # j = 0
.L1_j:
    cmpq    %r13, %rdx
    jge     .L1_next_i

    # B column base = &B[0][j]
    movq    -96(%rbp), %r8
    leaq    (, %rdx, 8), %r9
    addq    %r8, %r9             # r9 = &B[0][j]

    # B row stride
    movq    -120(%rbp), %r11     # r11 = nj*8

    # Inner loop over k
    movq    %r14, %r10           # r10 = k counter
    pxor    %xmm0, %xmm0
.L1_k:
    movsd   (%rax), %xmm1        # A[i][k]
    mulsd   (%r9), %xmm1         # A[i][k] * B[k][j]
    addsd   %xmm1, %xmm0
    addq    $8, %rax
    addq    %r11, %r9            # advance B ptr: += nj*8
    decq    %r10
    jne     .L1_k

    # Store tmp[i][j]
    leaq    (, %rdx, 8), %r10
    addq    %rsi, %r10
    movsd   %xmm0, (%r10)

    incq    %rdx
    jmp     .L1_j
.L1_next_i:
    incq    %rcx
    jmp     .L1_i
.L1_done:

    # ==========================================================
    # STEP 2: D[i][j] = alpha * (sum_p tmp[i][p]*C[p][j]) + beta * D[i][j]
    # ==========================================================
    xorq    %rcx, %rcx           # i = 0
.L2_i:
    cmpq    %r12, %rcx
    jge     .L2_done

    # tmp row base = &tmp[i][0]
    movq    -80(%rbp), %rdi
    movq    -120(%rbp), %rsi
    imulq   %rcx, %rsi
    addq    %rdi, %rsi           # rsi = &tmp[i][0]

    # D row base = &D[i][0]
    movq    -112(%rbp), %rdi
    movq    -128(%rbp), %rax
    imulq   %rcx, %rax
    addq    %rdi, %rax           # rax = &D[i][0]

    xorq    %rdx, %rdx           # j = 0
.L2_j:
    cmpq    %r15, %rdx
    jge     .L2_next_i

    # C column base = &C[0][j]
    movq    -104(%rbp), %r8
    leaq    (, %rdx, 8), %r9
    addq    %r8, %r9             # r9 = &C[0][j]

    # C row stride
    movq    -128(%rbp), %r11     # r11 = nl*8

    # Inner loop over p
    movq    %r13, %r10           # r10 = p counter (= nj)
    movq    %rsi, %r12           # r12 = tmp row ptr (temporarily)
    pxor    %xmm0, %xmm0
.L2_p:
    movsd   (%r12), %xmm1        # tmp[i][p]
    mulsd   (%r9), %xmm1         # tmp[i][p] * C[p][j]
    addsd   %xmm1, %xmm0
    addq    $8, %r12
    addq    %r11, %r9            # advance C ptr: += nl*8
    decq    %r10
    jne     .L2_p

    # D[i][j] = alpha * sum + beta * D[i][j]
    leaq    (, %rdx, 8), %r10
    addq    %rax, %r10           # r10 = &D[i][j]
    movsd   -64(%rbp), %xmm1     # alpha
    mulsd   %xmm0, %xmm1         # alpha * sum
    movsd   -72(%rbp), %xmm2     # beta
    mulsd   (%r10), %xmm2        # beta * D[i][j]
    addsd   %xmm2, %xmm1         # alpha*sum + beta*D
    movsd   %xmm1, (%r10)

    incq    %rdx
    jmp     .L2_j
.L2_next_i:
    incq    %rcx
    jmp     .L2_i
.L2_done:

    # Epilogue
    addq    $96, %rsp
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
