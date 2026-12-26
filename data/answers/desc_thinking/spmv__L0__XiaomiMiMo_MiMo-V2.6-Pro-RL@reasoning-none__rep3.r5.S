    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %r12
    pushq   %r13

    movq    24(%rsp), %r11          # r11 = y

    vzeroupper

    testq   %rdi, %rdi
    jz      .L_done

.L_row:
    movq    (%rdx), %r10            # r10 = rowptr[i]
    movq    8(%rdx), %rax           # rax = rowptr[i+1]
    addq    $8, %rdx                # advance &rowptr[i+1]
    subq    %r10, %rax              # rax = nnz

    leaq    (%r8, %r10, 8), %rsi    # rsi = &val[start]
    leaq    (%rcx, %r10, 8), %r12   # r12 = &col[start]

    xorpd   %xmm0, %xmm0            # s = 0
    testq   %rax, %rax
    jz      .L_store

    cmpq    $4, %rax
    jb      .L_scalar               # nnz < 4, use scalar only

    # ---- vector loop: 4 lanes via gather ----
    vpxord  %ymm0, %ymm0, %ymm0     # acc = 0
    vpcmpeqd %ymm5, %ymm5, %ymm5    # mask = all ones

.L_vec:
    vmovupd (%rsi), %ymm1           # values
    vmovupd (%r12), %ymm2           # col indices (int64)
    vpgatherqq %ymm3, (%r9, %ymm2, 8), %ymm5
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %r12
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .L_vec

    # Reduce ymm0 -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm6
    vaddpd  %xmm6, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm6, %xmm6   # xmm6[0] = xmm0[1]  -- careful: vunpckhpd xmm6, xmm0, xmm0 gives high of both
    vaddsd  %xmm6, %xmm0, %xmm0
