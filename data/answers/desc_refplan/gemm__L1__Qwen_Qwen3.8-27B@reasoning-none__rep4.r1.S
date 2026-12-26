.text
.globl gemm
.type gemm, @function

gemm:
    # rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
    # xmm0 = alpha, xmm1 = beta

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rbx = nj & ~3 (end of vector part)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Broadcast beta to ymm5 (use shufpd)
    movsd   %xmm1, %xmm5
    unpcklpd %xmm5, %xmm5      # xmm5 = [beta, beta]
    movd    %xmm5, %ymm5       # ymm5 = [beta, beta, 0, 0]
    punpcklqdq %ymm5, %ymm5    # ymm5 = [beta, beta, beta, beta]

row_loop:
    testq   %rdi, %rdi
    jle     .Lend_rows

    # ---- Scale C row by beta ----
    # Vector part: j from 0 to rbx-1, step 4
    movq    %rbx, %rax          # j index
    movq    %rcx, %r12          # C row pointer

.Lbeta_vec:
    cmpq    %rbx, %rax
    jge     .Lbeta_scalar
    vmovupd 0(%r12,%rax,8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, 0(%r12,%rax,8)
    addq    $4, %rax
    jmp     .Lbeta_vec

.Lbeta_scalar:
    # Scalar part: j from rbx to nj-1
    movq    %rbx, %rax
.Lbeta_scalar_loop:
    cmpq    %rsi, %rax
    jge     .Lk_loop
    vmovsd  0(%r12,%rax,8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r12,%rax,8)
    addq    $1, %rax
    jmp     .Lbeta_scalar_loop

    # ---- K loop ----
.Lk_loop:
    xorl    %r11d, %r11d       # k = 0

.Lk_test:
    cmpq    %rdx, %r11
    jge     .Lnext_row

    # s = alpha * A[i][k]
    # A[i][k] is at r8 + 8*k
    vmovsd  0(%r8,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2   # xmm2 = alpha * A[i][k]

    # Broadcast s to ymm2 (use shufpd)
    unpcklpd %xmm2, %xmm2      # xmm2 = [s, s]
    movd    %xmm2, %ymm2       # ymm2 = [s, s, 0, 0]
    punpcklqdq %ymm2, %ymm2    # ymm2 = [s, s, s, s]

    # r10 = row k of B = r9 + 8*k*nj
    movq    %r11, %rax
    imulq   %rsi, %rax            # rax = k * nj
    leaq    0(%r9,%rax,8), %r10   # r10 = B + 8*k*nj

    # Vector part: j from 0 to rbx-1, step 4
    xorl    %eax, %eax           # j = 0

.Lvec_k:
    cmpq    %rbx, %rax
    jge     .Lscalar_k
    vmovupd 0(%r12,%rax,8), %ymm3
    vmovupd 0(%r10,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4   # ymm4 = s * B[k][j..j+3]
    vaddpd  %ymm4, %ymm3, %ymm3   # C[i][j..j+3] += s * B[k][j..j+3]
    vmovupd %ymm3, 0(%r12,%rax,8)
    addq    $4, %rax
    jmp     .Lvec_k

.Lscalar_k:
    # Scalar part: j from rbx to nj-1
    movq    %rbx, %rax
.Lscalar_k_loop:
    cmpq    %rsi, %rax
    jge     .Lk_advance
    vmovsd  0(%r12,%rax,8), %xmm3
    vmovsd  0(%r10,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4   # xmm4 = s * B[k][j]
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, 0(%r12,%rax,8)
    addq    $1, %rax
    jmp     .Lscalar_k_loop

.Lk_advance:
    addq    $1, %r11
    jmp     .Lk_test

.Lnext_row:
    # Advance C row by 8*nj, A row by 8*nk
    leaq    0(%rcx,%rsi,8), %rcx
    leaq    0(%r8,%rdx,8), %r8
    decq    %rdi
    jmp     row_loop

.Lend_rows:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size gemm, .-gemm
