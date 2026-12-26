.text
.globl gemm
.type gemm, @function
.size gemm, .-gemm

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $160, %rsp

    # Save YMM 8-15 (full 256 bits)
    vmovaps %ymm8,  0(%rsp)
    vmovaps %ymm9,  16(%rsp)
    vmovaps %ymm10, 32(%rsp)
    vmovaps %ymm11, 48(%rsp)
    vmovaps %ymm12, 64(%rsp)
    vmovaps %ymm13, 80(%rsp)
    vmovaps %ymm14, 96(%rsp)
    vmovaps %ymm15, 112(%rsp)

    # Save arguments to registers
    # %rdi=ni %rsi=nj %rdx=nk %xmm0=alpha %xmm1=beta %rcx=C %r8=A %r9=B
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # C
    movq    %r8,  %rbx        # A
    movq    %r9,  %r11        # B

    # Precompute nj/8 and nj%8
    movq    %r13, %rax
    xorq    %rdx, %rdx
    movq    $8, %rsi
    divq    %rsi
    movq    %rax, 128(%rsp)   # nj/8
    movq    %rdx, 136(%rsp)   # nj%8

    # Broadcast alpha and beta
    movapd  %xmm1, %xmm2       # save beta
    vbroadcastsd %xmm0, %ymm1  # ymm1 = broadcast(alpha)
    vbroadcastsd %xmm2, %ymm0  # ymm0 = broadcast(beta)

    # Outer loop: for i = 0 .. ni-1
    xorq    %r10, %r10
.Lloop_i:
    cmpq    %r12, %r10
    jge     .Ldone

    # rsi = &C[i][0]
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax), %rsi

    # r8 = &A[i][0]
    movq    %r10, %rax
    imulq   %r14, %rax
    leaq    (%rbx, %rax), %r8

    # --- Scale C row by beta ---
    movq    %rsi, %rdi
    movq    128(%rsp), %rax       # nj/8
    testq   %rax, %rax
    je      .Lscale_scalar
.Lscale_vec:
    vmovupd 0(%rdi), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, 0(%rdi)
    addq    $64, %rdi
    decq    %rax
    jne     .Lscale_vec
.Lscale_scalar:
    movq    136(%rsp), %rdx       # nj%8
    testq   %rdx, %rdx
    je      .Lscale_done
.Lscale_scl:
    vmovsd  0(%rdi), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, 0(%rdi)
    addq    $8, %rdi
    decq    %rdx
    jne     .Lscale_scl
.Lscale_done:

    # --- Accumulate over k ---
    testq   %r14, %r14
    je      .Lnext_i

    xorq    %r9, %r9              # k = 0
.Lloop_k:
    cmpq    %r14, %r9
    jge     .Lnext_i

    # a_val = alpha * A[i][k]
    movq    %r9, %rax
    sall    $3, %rax
    vmovsd  0(%r8, %rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # B row pointer: &B[k][0] = B + k*nj
    movq    %r9, %rax
    imulq   %r13, %rax
    leaq    (%r11, %rax), %rcx

    # C row: reset to start
    movq    %rsi, %rdi

    # Vector accumulation (8 doubles at a time)
    movq    128(%rsp), %rax       # nj/8
    testq   %rax, %rax
    je      .Laccum_scalar
.Laccum_vec:
    vmovupd 0(%rcx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd 0(%rdi), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, 0(%rdi)
    addq    $64, %rcx
    addq    $64, %rdi
    decq    %rax
    jne     .Laccum_vec
.Laccum_scalar:
    movq    136(%rsp), %rdx       # nj%8
    testq   %rdx, %rdx
    je      .Laccum_done
.Laccum_scl:
    vmovsd  0(%rcx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  0(%rdi), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, 0(%rdi)
    addq    $8, %rcx
    addq    $8, %rdi
    decq    %rdx
    jne     .Laccum_scl
.Laccum_done:

    incq    %r9
    jmp     .Lloop_k
.Lnext_i:
    incq    %r10
    jmp     .Lloop_i
.Ldone:
    vzeroupper
    vmovaps  0(%rsp), %ymm8
    vmovaps  16(%rsp), %ymm9
    vmovaps  32(%rsp), %ymm10
    vmovaps  48(%rsp), %ymm11
    vmovaps  64(%rsp), %ymm12
    vmovaps  80(%rsp), %ymm13
    vmovaps  96(%rsp), %ymm14
    vmovaps  112(%rsp), %ymm15
    addq    $160, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
