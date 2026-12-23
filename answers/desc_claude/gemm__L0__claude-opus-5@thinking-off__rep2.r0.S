    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# rdi=ni  rsi=nj  rdx=nk  xmm0=alpha  xmm1=beta  rcx=C  r8=A  r9=B

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14          # alpha
    vbroadcastsd %xmm1, %ymm15          # beta

    # Trivial exits
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    mov     %rdi, %r10                  # ni
    mov     %rdx, %r11                  # nk

    # byte strides
    mov     %rsi, %r12
    shl     $3, %r12                    # nj*8  (row stride of C and B)
    mov     %r11, %r13
    shl     $3, %r13                    # nk*8  (row stride of A)

    mov     %rcx, %rbx                  # C row pointer
    mov     %r8, %r14                   # A row pointer

.Li_loop:
    # ---- Phase 1: C[i][*] *= beta ----
    xor     %rax, %rax                  # j
    mov     %rsi, %rdi
    and     $-16, %rdi                  # nj rounded down to 16
    jz      .Lbeta_tail8_chk

.Lbeta16:
    vmulpd  (%rbx,%rax,8), %ymm15, %ymm0
    vmulpd  32(%rbx,%rax,8), %ymm15, %ymm1
    vmulpd  64(%rbx,%rax,8), %ymm15, %ymm2
    vmulpd  96(%rbx,%rax,8), %ymm15, %ymm3
    vmovupd %ymm0, (%rbx,%rax,8)
    vmovupd %ymm1, 32(%rbx,%rax,8)
    vmovupd %ymm2, 64(%rbx,%rax,8)
    vmovupd %ymm3, 96(%rbx,%rax,8)
    add     $16, %rax
    cmp     %rdi, %rax
    jb      .Lbeta16

.Lbeta_tail8_chk:
    mov     %rsi, %rdi
    sub     %rax, %rdi
    cmp     $8, %rdi
    jb      .Lbeta_tail4_chk
    vmulpd  (%rbx,%rax,8), %ymm15, %ymm0
    vmulpd  32(%rbx,%rax,8), %ymm15, %ymm1
    vmovupd %ymm0, (%rbx,%rax,8)
    vmovupd %ymm1, 32(%rbx,%rax,8)
    add     $8, %rax

.Lbeta_tail4_chk:
    mov     %rsi, %rdi
    sub     %rax, %rdi
    cmp     $4, %rdi
    jb      .Lbeta_tail1_chk
    vmulpd  (%rbx,%rax,8), %ymm15, %ymm0
    vmovupd %ymm0, (%rbx,%rax,8)
    add     $4, %rax

.Lbeta_tail1_chk:
    cmp     %rsi, %rax
    jae     .Lbeta_done
.Lbeta1:
    vmulsd  (%rbx,%rax,8), %xmm15, %xmm0
    vmovsd  %xmm0, (%rbx,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lbeta1

.Lbeta_done:
    # ---- Phase 2: for k, C[i][*] += alpha*A[i][k]*B[k][*] ----
    test    %r11, %r11
    jle     .Lnext_i

    mov     %r9, %r15                   # B row pointer (k = 0)
    xor     %rdx, %rdx                  # k

.Lk_loop:
    # scale = alpha * A[i][k]
    vmulsd  (%r14,%rdx,8), %xmm14, %xmm13
    vbroadcastsd %xmm13, %ymm13
    # skip if zero?  (not required; just compute)

    xor     %rax, %rax                  # j
    mov     %rsi, %rdi
    and     $-16, %rdi
    jz      .Lk_tail8_chk

.Lk16:
    vmulpd  (%r15,%rax,8), %ymm13, %ymm0
    vmulpd  32(%r15,%rax,8), %ymm13, %ymm1
    vmulpd  64(%r15,%rax,8), %ymm13, %ymm2
    vmulpd  96(%r15,%rax,8), %ymm13, %ymm3
    vaddpd  (%rbx,%rax,8), %ymm0, %ymm0
    vaddpd  32(%rbx,%rax,8), %ymm1, %ymm1
    vaddpd  64(%rbx,%rax,8), %ymm2, %ymm2
    vaddpd  96(%rbx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm0, (%rbx,%rax,8)
    vmovupd %ymm1, 32(%rbx,%rax,8)
    vmovupd %ymm2, 64(%rbx,%rax,8)
    vmovupd %ymm3, 96(%rbx,%rax,8)
    add     $16, %rax
    cmp     %rdi, %rax
    jb      .Lk16

.Lk_tail8_chk:
    mov     %rsi, %rdi
    sub     %rax, %rdi
    cmp     $8, %rdi
    jb      .Lk_tail4_chk
    vmulpd  (%r15,%rax,8), %ymm13, %ymm0
    vmulpd  32(%r15,%rax,8), %ymm13, %ymm1
    vaddpd  (%rbx,%rax,8), %ymm0, %ymm0
    vaddpd  32(%rbx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm0, (%rbx,%rax,8)
    vmovupd %ymm1, 32(%rbx,%rax,8)
    add     $8, %rax

.Lk_tail4_chk:
    mov     %rsi, %rdi
    sub     %rax, %rdi
    cmp     $4, %rdi
    jb      .Lk_tail1_chk
    vmulpd  (%r15,%rax,8), %ymm13, %ymm0
    vaddpd  (%rbx,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rax,8)
    add     $4, %rax

.Lk_tail1_chk:
    cmp     %rsi, %rax
    jae     .Lk_next
.Lk1:
    vmulsd  (%r15,%rax,8), %xmm13, %xmm0
    vaddsd  (%rbx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lk1

.Lk_next:
    add     %r12, %r15                  # B += nj*8
    inc     %rdx
    cmp     %r11, %rdx
    jb      .Lk_loop

.Lnext_i:
    add     %r12, %rbx                  # C row += nj*8
    add     %r13, %r14                  # A row += nk*8
    dec     %r10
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
