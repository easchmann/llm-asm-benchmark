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

    # Save arguments and constants
    movq    %rdi, %rbx          # i loop counter (ni)
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r12          # C base pointer
    movq    %r8, %r10           # A base pointer
    movq    %r9, %r11           # B base pointer
    vmovapd %xmm0, %xmm12       # alpha
    vmovapd %xmm1, %xmm13       # beta

    # Precompute strides (in elements, not bytes)
    # We'll multiply by 8 when addressing

    # Outer loop over i
    xorl    %ebx, %ebx          # i = 0
.Lloop_i:
    cmpq    %rdi, %rbx
    jge     .Lend_i

    # Compute C row base = &C[i][0]
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%r12,%rax,8), %rcx # rcx = &C[i][0]

    # ---- Multiply C row by beta (vectorized 4 doubles at a time) ----
    vbroadcastsd %xmm13, %ymm15  # beta broadcast
    xorl    %esi, %esi           # j = 0

.Lbeta_loop:
    cmpq    %r13, %rsi
    jge     .Lbeta_done
    # Check if we can do 4 at once
    movq    %r13, %rax
    subq    %rsi, %rax
    cmpq    $4, %rax
    jl      .Lbeta_scalar

    vmovupd (%rcx,%rsi,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rsi,8)
    addq    $4, %rsi
    jmp     .Lbeta_loop

.Lbeta_scalar:
    vmovsd  (%rcx,%rsi,8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rsi,8)
    incq    %rsi
    jmp     .Lbeta_loop

.Lbeta_done:

    # ---- Compute A row base = &A[i][0] ----
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%r10,%rax,8), %r8   # r8 = &A[i][0]

    # Outer loop over k
    xorl    %edx, %edx           # k = 0
.Lloop_k:
    cmpq    %r14, %rdx
    jge     .Lnext_i

    # alpha * A[i][k] -> scalar in xmm10 (broadcast to ymm10 for vector ops)
    vmovsd  (%r8,%rdx,8), %xmm10
    vmulsd  %xmm12, %xmm10, %xmm10
    vbroadcastsd %xmm10, %ymm10

    # Compute B row = &B[k][0]
    movq    %rdx, %rax
    imulq   %r13, %rax
    leaq    (%r11,%rax,8), %r9   # r9 = &B[k][0]

    # Inner loop over j (vectorized 4 doubles at a time)
    xorl    %esi, %esi           # j = 0
.Lloop_j:
    cmpq    %r13, %rsi
    jge     .Ldone_j

    movq    %r13, %rax
    subq    %rsi, %rax
    cmpq    $4, %rax
    jl      .Lscalar_j

    vmovupd (%rcx,%rsi,8), %ymm0
    vmovupd (%r9,%rsi,8), %ymm1
    vmulpd  %ymm10, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rsi,8)
    addq    $4, %rsi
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
