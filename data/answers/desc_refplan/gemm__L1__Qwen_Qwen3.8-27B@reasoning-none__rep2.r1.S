.text
.globl gemm
.type gemm, @function

gemm:
    # rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
    pushq   %rbx

    # r14 = 8 * nj (bytes per row)
    # r15 = 8 * nk (bytes per A row)
    movq    %rsi, %r14
    salq    $3, %r14
    movq    %rdx, %r15
    salq    $3, %r15

    # rbx = nj & ~3
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Broadcast beta to ymm5
    vmovsd  %xmm1, %xmm5
    vbroadcastsd %xmm5, %ymm5

.Lrow_loop:
    testq   %rdi, %rdi
    je      .Ldone_rows

    # Scale C row by beta
    movq    %rcx, %r12      # r12 = C row pointer
    xorq    %r13, %r13      # j = 0

    # Vector part
.Lscale_vec:
    cmpq    %rbx, %r13
    je      .Lscale_scalar
    vmovupd (%r12,%r13,8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r13,8)
    addq    $4, %r13
    jmp     .Lscale_vec

.Lscale_scalar:
    # r13 = rbx
.Lscale_scalar_loop:
    cmpq    %rsi, %r13
    je      .Lk_loop_setup
    movsd   (%r12,%r13,8), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%r13,8)
    addq    $1, %r13
    jmp     .Lscale_scalar_loop

.Lk_loop_setup:
    movq    %r9, %r10       # r10 = B row pointer
    xorq    %r11, %r11      # k = 0

.Lk_loop:
    cmpq    %rdx, %r11
    je      .Lnext_row

    # s = alpha * A[i][k]
    movsd   (%r8,%r11,8), %xmm2
    mulsd   %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorq    %rax, %rax      # j = 0
.Lk_vec:
    cmpq    %rbx, %rax
    je      .Lk_scalar
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lk_vec

.Lk_scalar:
.Lk_scalar_loop:
    cmpq    %rsi, %rax
    je      .Lk_done
    movsd   (%r10,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%rcx,%rax,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .Lk_scalar_loop

.Lk_done:
    addq    $1, %r11
    addq    %r14, %r10
    jmp     .Lk_loop

.Lnext_row:
    addq    %r14, %rcx
    addq    %r15, %r8
    decq    %rdi
    jmp     .Lrow_loop

.Ldone_rows:
    popq    %rbx
    vzeroupper
    ret

.size gemm, .-gemm
