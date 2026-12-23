    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V calling convention:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha and beta in xmm12, xmm13
    vmovapd %xmm0, %xmm12
    vmovapd %xmm1, %xmm13

    # Constants (zero)
    vxorpd  %xmm14, %xmm14, %xmm14   # 0.0

    # r10 = &A, r11 = &B
    movq    %r8, %r10
    movq    %r9, %r11
    movq    %rcx, %r12               # r12 = C

    # Store nj, nk in r13, r14
    movq    %rsi, %r13
    movq    %rdx, %r14

    # Precompute nj*8 for stride in bytes
    leaq    (,%rsi,8), %r15          # r15 = nj * 8

    # ---- Outer loop over i ----
    xorl    %ebx, %ebx               # i = 0
.Lloop_i:
    cmpq    %rdi, %rbx
    jge     .Lend_i

    # Compute C row base = C + i*nj
    movq    %r12, %rcx               # rcx = C base
    movq    %rbx, %rax               # i
    imulq   %r13, %rax               # i*nj
    leaq    (%r12,%rax,8), %rcx      # rcx = &C[i][0]

    # ---- Multiply C row by beta ----
    # Vectorized beta multiply (8 doubles at a time)
    vbroadcastsd %xmm13, %ymm15      # beta in all lanes
    xorl    %esi, %esi               # j = 0
.Lbeta_loop:
    cmpq    %r13, %rsi
    jge     .Lbeta_done
    # Check if we can do 8 at once
    movq    %r13, %rax
    subq    %rsi, %rax
    cmpq    $8, %rax
    jl      .Lbeta_scalar

    vmovupd (%rcx,%rsi,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rsi,8)
    addq    $8, %rsi
    jmp     .Lbeta_loop

.Lbeta_scalar:
    vmovsd  (%rcx,%rsi,8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rsi,8)
    incq    %rsi
    jmp     .Lbeta_loop

.Lbeta_done:

    # ---- Now: C += alpha * A[i][*] * B[*][*]
    # Compute A row base = A + i*nk
    movq    %r10, %r8                # r8 = A base
    movq    %rbx, %rax               # i
    imulq   %r14, %rax               # i*nk
    leaq    (%r8,%rax,8), %r8       # r8 = &A[i][0]
    # C row stays in rcx

    # Loop over k
    xorl    %edx, %edx               # k = 0
.Lloop_k:
    cmpq    %r14, %rdx
    jge     .Lnext_i

    # alpha * A[i][k]  -> scalar in xmm10
    vmovsd  (%r8,%rdx,8), %xmm10
    vmulsd  %xmm12, %xmm10, %xmm10
    vbroadcastsd %xmm10, %ymm10      # alphaA in all lanes

    # B row = k*nj
    movq    %rdx, %rax
    imulq   %r13, %rax
    leaq    (%r11,%rax,8), %r9       # r9 = &B[k][0]

    # j loop, vectorized
    xorl    %esi, %esi               # j = 0
.Lloop_j:
    cmpq    %r13, %rsi
    jge     .Ldone_j

    # Check if we can do 8 at once
    movq    %r13, %rax
    subq    %rsi, %rax
    cmpq    $8, %rax
    jl      .Lscalar_j

    vmovupd (%rcx,%rsi,8), %ymm0
    vmovupd (%r9,%rsi,8), %ymm1
    vmulpd  %ymm10, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rsi,8)
    addq    $8, %rsi
    jmp     .Lloop_j

.Lscalar_j:
    vmovsd  (%rcx,%rsi,8), %xmm0
    vmovsd  (%r9,%rsi,8), %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rsi,8)
    incq    %rsi
    jmp     .Lloop_j

.Ldone_j:
    incq    %rdx
    jmp     .Lloop_k

.Lnext_i:
    incq    %rbx
    jmp     .Lloop_i

.Lend_i:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
