    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # ---- Phase 1: C[i][j] *= beta  (whole array of ni*nj doubles) ----
    mov     %rdi, %r10          # ni
    imul    %rsi, %r10          # total = ni*nj
    vbroadcastsd %xmm1, %ymm2   # beta broadcast

    xor     %rax, %rax          # index
    mov     %r10, %r11
    and     $-16, %r11          # count rounded down to multiple of 16
    jmp     .Lscale_chk16
.Lscale_loop16:
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm3
    vmulpd  32(%rcx,%rax,8), %ymm2, %ymm4
    vmulpd  64(%rcx,%rax,8), %ymm2, %ymm5
    vmulpd  96(%rcx,%rax,8), %ymm2, %ymm6
    vmovupd %ymm3, (%rcx,%rax,8)
    vmovupd %ymm4, 32(%rcx,%rax,8)
    vmovupd %ymm5, 64(%rcx,%rax,8)
    vmovupd %ymm6, 96(%rcx,%rax,8)
    add     $16, %rax
.Lscale_chk16:
    cmp     %r11, %rax
    jb      .Lscale_loop16

    mov     %r10, %r11
    and     $-4, %r11
    jmp     .Lscale_chk4
.Lscale_loop4:
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    add     $4, %rax
.Lscale_chk4:
    cmp     %r11, %rax
    jb      .Lscale_loop4

    jmp     .Lscale_chk1
.Lscale_loop1:
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    add     $1, %rax
.Lscale_chk1:
    cmp     %r10, %rax
    jb      .Lscale_loop1

    # ---- Phase 2: C += alpha * A * B ----
    # Loop i over rows of A/C, k over columns of A, j over columns of B/C.
    # Registers:
    #   rdi = ni, rsi = nj, rdx = nk
    #   rcx = C row pointer, r8 = A row pointer, r9 = B base
    #   ymm0/xmm0 = alpha

    # Precompute byte strides
    mov     %rsi, %r12
    shl     $3, %r12            # nj*8  (C row stride, B row stride)
    mov     %rdx, %r13
    shl     $3, %r13            # nk*8  (A row stride)

    # j-loop bounds (element counts)
    mov     %rsi, %r14
    and     $-16, %r14          # nj16
    mov     %rsi, %r15
    and     $-4, %r15           # nj4

    mov     %rdi, %rbx          # i counter

.Li_loop:
    # per-i: A row = r8, C row = rcx, B pointer starts at r9
    mov     %r9, %r10           # B row pointer
    mov     %r8, %r11           # A element pointer
    mov     %rdx, %rdi          # k counter (ni no longer needed, rbx holds count)

.Lk_loop:
    vmovsd  (%r11), %xmm7
    vmulsd  %xmm0, %xmm7, %xmm7     # a = alpha * A[i][k]
    vbroadcastsd %xmm7, %ymm8

    xor     %rax, %rax              # j index

    cmp     %r14, %rax
    jae     .Lj_chk4
.Lj_loop16:
    vmovupd (%r10,%rax,8), %ymm1
    vmovupd 32(%r10,%rax,8), %ymm2
    vmovupd 64(%r10,%rax,8), %ymm3
    vmovupd 96(%r10,%rax,8), %ymm4
    vmulpd  %ymm8, %ymm1, %ymm1
    vmulpd  %ymm8, %ymm2, %ymm2
    vmulpd  %ymm8, %ymm3, %ymm3
    vmulpd  %ymm8, %ymm4, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  32(%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  64(%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  96(%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm1, (%rcx,%rax,8)
    vmovupd %ymm2, 32(%rcx,%rax,8)
    vmovupd %ymm3, 64(%rcx,%rax,8)
    vmovupd %ymm4, 96(%rcx,%rax,8)
    add     $16, %rax
    cmp     %r14, %rax
    jb      .Lj_loop16

.Lj_chk4:
    cmp     %r15, %rax
    jae     .Lj_chk1
.Lj_loop4:
    vmovupd (%r10,%rax,8), %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1
    vaddpd  (%rcx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)
    add     $4, %rax
    cmp     %r15, %rax
    jb      .Lj_loop4

.Lj_chk1:
    cmp     %rsi, %rax
    jae     .Lk_next
.Lj_loop1:
    vmovsd  (%r10,%rax,8), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vaddsd  (%rcx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)
    add     $1, %rax
    cmp     %rsi, %rax
    jb      .Lj_loop1

.Lk_next:
    add     $8, %r11            # next A element in row
    add     %r12, %r10          # next B row
    dec     %rdi
    jnz     .Lk_loop

    add     %r12, %rcx          # next C row
    add     %r13, %r8           # next A row
    dec     %rbx
    jnz     .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
