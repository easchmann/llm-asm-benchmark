    .text
    .globl gemm
gemm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
    # alpha in xmm0, beta in xmm1

    # Save loop bounds in callee-saved registers
    movq    %rdi, %r12           # r12 = ni
    movq    %rsi, %r13           # r13 = nj
    movq    %rdx, %rbx           # rbx = nk

    # Compute vector end = nj & -4
    movq    %r13, %r14
    andq    $-4, %r14            # r14 = largest multiple of 4 <= nj

    # Broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5

    # Initialize row counter
    xorl    %edi, %edi           # i = 0

.Lrow_loop:
    cmpq    %r12, %rdi
    jae     .Ldone

    # Scale C row by beta
    xorl    %eax, %eax           # j = 0
    cmpq    %r14, %rax
    jae     .Lbeta_scalar

.Lbeta_vector:
    vmovupd (%rcx,%rax,8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r14, %rax
    jb      .Lbeta_vector

.Lbeta_scalar:
    cmpq    %r13, %rax
    jae     .Lbeta_done
    movsd   (%rcx,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lbeta_scalar

.Lbeta_done:
    # k loop
    xorl    %r11d, %r11d         # k = 0
    movq    %r9, %r10            # r10 = B + k*nj

.Lk_loop:
    cmpq    %rbx, %r11
    jae     .Lnext_row

    # s = alpha * A[i][k]
    movsd   (%r8,%r11,8), %xmm2
    mulsd   %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vector part over columns
    xorl    %eax, %eax           # j = 0
    cmpq    %r14, %rax
    jae     .Lmul_scalar

.Lmul_vector:
    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r14, %rax
    jb      .Lmul_vector

.Lmul_scalar:
    cmpq    %r13, %rax
    jae     .Lk_done_inner
    movsd   (%r10,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%rcx,%rax,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lmul_scalar

.Lk_done_inner:
    # Advance B row pointer by nj
    addq    %r13, %r10
    incq    %r11
    jmp     .Lk_loop

.Lnext_row:
    # Advance C row by nj, A row by nk
    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %rcx
    movq    %rbx, %rax
    shlq    $3, %rax
    addq    %rax, %r8
    incq    %rdi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
