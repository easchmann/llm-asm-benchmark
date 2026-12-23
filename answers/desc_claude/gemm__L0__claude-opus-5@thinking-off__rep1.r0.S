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

    # Trivial exits
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    # broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14          # alpha
    vbroadcastsd %xmm1, %ymm15          # beta

    mov     %rdi, %r10                  # ni
    mov     %rsi, %r11                  # nj
    mov     %rdx, %r12                  # nk

    # byte strides
    mov     %r11, %r13
    shl     $3, %r13                    # nj*8  (row stride of C and B)
    mov     %r12, %r14
    shl     $3, %r14                    # nk*8  (row stride of A)

    mov     %rcx, %rbx                  # C row pointer
    mov     %r8,  %r15                   # A row pointer

    xor     %rax, %rax                  # i = 0

.Li_loop:
    # ---------------- scale row of C by beta ----------------
    xor     %rdi, %rdi                  # j = 0
    mov     %r11, %rsi
    and     $-16, %rsi                  # nj rounded down to 16
    je      .Lbeta_tail8_chk
.Lbeta_16:
    vmulpd  (%rbx,%rdi,8), %ymm15, %ymm0
    vmulpd  32(%rbx,%rdi,8), %ymm15, %ymm1
    vmulpd  64(%rbx,%rdi,8), %ymm15, %ymm2
    vmulpd  96(%rbx,%rdi,8), %ymm15, %ymm3
    vmovupd %ymm0, (%rbx,%rdi,8)
    vmovupd %ymm1, 32(%rbx,%rdi,8)
    vmovupd %ymm2, 64(%rbx,%rdi,8)
    vmovupd %ymm3, 96(%rbx,%rdi,8)
    add     $16, %rdi
    cmp     %rsi, %rdi
    jb      .Lbeta_16

.Lbeta_tail8_chk:
    mov     %r11, %rsi
    sub     %rdi, %rsi
    cmp     $4, %rsi
    jb      .Lbeta_tail1_chk
.Lbeta_4:
    vmulpd  (%rbx,%rdi,8), %ymm15, %ymm0
    vmovupd %ymm0, (%rbx,%rdi,8)
    add     $4, %rdi
    mov     %r11, %rsi
    sub     %rdi, %rsi
    cmp     $4, %rsi
    jae     .Lbeta_4

.Lbeta_tail1_chk:
    cmp     %r11, %rdi
    jae     .Lbeta_done
.Lbeta_1:
    vmulsd  (%rbx,%rdi,8), %xmm15, %xmm0
    vmovsd  %xmm0, (%rbx,%rdi,8)
    add     $1, %rdi
    cmp     %r11, %rdi
    jb      .Lbeta_1
.Lbeta_done:

    # ---------------- k loop ----------------
    test    %r12, %r12
    jle     .Lk_done

    mov     %r9, %rcx                   # B row pointer (k=0)
    xor     %rdx, %rdx                  # k = 0

.Lk_loop:
    # scalar = alpha * A[i*nk + k]
    vmulsd  (%r15,%rdx,8), %xmm14, %xmm13
    vbroadcastsd %xmm13, %ymm13

    xor     %rdi, %rdi                  # j = 0
    mov     %r11, %rsi
    and     $-16, %rsi
    je      .Lj_tail4_chk

.Lj_16:
    vmovupd (%rcx,%rdi,8), %ymm0
    vmovupd 32(%rcx,%rdi,8), %ymm1
    vmovupd 64(%rcx,%rdi,8), %ymm2
    vmovupd 96(%rcx,%rdi,8), %ymm3
    vmulpd  %ymm13, %ymm0, %ymm0
    vmulpd  %ymm13, %ymm1, %ymm1
    vmulpd  %ymm13, %ymm2, %ymm2
    vmulpd  %ymm13, %ymm3, %ymm3
    vaddpd  (%rbx,%rdi,8), %ymm0, %ymm0
    vaddpd  32(%rbx,%rdi,8), %ymm1, %ymm1
    vaddpd  64(%rbx,%rdi,8), %ymm2, %ymm2
    vaddpd  96(%rbx,%rdi,8), %ymm3, %ymm3
    vmovupd %ymm0, (%rbx,%rdi,8)
    vmovupd %ymm1, 32(%rbx,%rdi,8)
    vmovupd %ymm2, 64(%rbx,%rdi,8)
    vmovupd %ymm3, 96(%rbx,%rdi,8)
    add     $16, %rdi
    cmp     %rsi, %rdi
    jb      .Lj_16

.Lj_tail4_chk:
    mov     %r11, %rsi
    sub     %rdi, %rsi
    cmp     $4, %rsi
    jb      .Lj_tail1_chk
.Lj_4:
    vmovupd (%rcx,%rdi,8), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vaddpd  (%rbx,%rdi,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rdi,8)
    add     $4, %rdi
    mov     %r11, %rsi
    sub     %rdi, %rsi
    cmp     $4, %rsi
    jae     .Lj_4

.Lj_tail1_chk:
    cmp     %r11, %rdi
    jae     .Lj_done
.Lj_1:
    vmovsd  (%rcx,%rdi,8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vaddsd  (%rbx,%rdi,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rdi,8)
    add     $1, %rdi
    cmp     %r11, %rdi
    jb      .Lj_1
.Lj_done:

    add     %r13, %rcx                  # B += nj (next k row)
    add     $1, %rdx
    cmp     %r12, %rdx
    jb      .Lk_loop

.Lk_done:
    add     %r13, %rbx                  # C row += nj
    add     %r14, %r15                  # A row += nk
    add     $1, %rax
    cmp     %r10, %rax
    jb      .Li_loop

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
