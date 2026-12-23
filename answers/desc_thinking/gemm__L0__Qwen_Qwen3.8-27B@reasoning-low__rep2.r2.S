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
    subq    $32, %rsp

    # Save arguments (System V: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B)
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # C
    movq    %r8,  %rbx        # A
    movq    %r9,  %r11        # B

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm6    # ymm6 = {alpha, alpha, alpha, alpha}
    vbroadcastsd  %xmm1, %ymm7    # ymm7 = {beta, beta, beta, beta}

    # Precompute nj/8 and nj%8, store on stack
    movq    %r13, %rax
    xorq    %rdx, %rdx
    movq    $8, %rcx
    divq    %rcx
    movq    %rax, 0(%rsp)     # nj/8
    movq    %rdx, 8(%rsp)     # nj%8

    # ===== Outer i loop =====
    xorq    %r10, %r10
.Li:
    cmpq    %r12, %r10
    jge     .Lend

    # Compute row pointers
    # %rcx = &C[i][0] = C + i*nj*8
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %rcx

    # %r8 = &A[i][0] = A + i*nk*8
    movq    %r10, %rax
    imulq   %r14, %rax
    leaq    (%rbx, %rax, 8), %r8

    # --- Scale C[i] by beta ---
    movq    %rcx, %rdi                # %rdi = pointer into C row
    movq    0(%rsp), %rax            # nj/8
.Lscale_vec:
    testq   %rax, %rax
    je      .Lscale_scalar
    vmovupd (%rdi), %ymm3
    vmulpd  %ymm7, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    addq    $64, %rdi
    decq    %rax
    jmp     .Lscale_vec
.Lscale_scalar:
    movq    8(%rsp), %rdx            # nj%8
.Lscale_scl:
    testq   %rdx, %rdx
    je      .Lscale_done
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi)
    addq    $8, %rdi
    decq    %rdx
    jmp     .Lscale_scl
.Lscale_done:

    # --- K loop: C[i][j] += alpha * A[i][k] * B[k][j] ---
    xorq    %r9, %r9
.Lk:
    cmpq    %r14, %r9
    jge     .Lnext_i

    # Compute alpha * A[i][k] and broadcast
    vmovsd  (%r8, %r9, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # %rsi = &B[k][0] = B + k*nj*8
    movq    %r9, %rax
    imulq   %r13, %rax
    leaq    (%r11, %rax, 8), %rsi

    # Reset C pointer to start of row
    movq    %rcx, %rdi

    # Vector accumulation (8 doubles at a time)
    movq    0(%rsp), %rax            # nj/8
.Laccum_vec:
    testq   %rax, %rax
    je      .Laccum_scalar
    vmovupd (%rsi), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rdi), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi)
    addq    $64, %rsi
    addq    $64, %rdi
    decq    %rax
    jmp     .Laccum_vec
.Laccum_scalar:
    movq    8(%rsp), %rdx            # nj%8
.Laccum_scl:
    testq   %rdx, %rdx
    je      .Laccum_done
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%rdi), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jmp     .Laccum_scl
.Laccum_done:

    incq    %r9
    jmp     .Lk
.Lnext_i:
    incq    %r10
    jmp     .Li

.Lend:
    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
