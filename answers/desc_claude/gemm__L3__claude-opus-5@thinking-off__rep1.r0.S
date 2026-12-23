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

    # Sanity: ni, nj, nk >= 1 guaranteed, but guard anyway.
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14        # alpha (4x)
    vbroadcastsd %xmm1, %ymm15        # beta  (4x)

    # ---------------------------------------------------------------
    # Phase 1: C[i][j] *= beta  for all i,j
    # ---------------------------------------------------------------
    mov     %rcx, %r10                # row pointer into C
    mov     %rdi, %r11                # i counter

.Lbeta_row:
    xor     %rbx, %rbx                # j = 0
    mov     %rsi, %rax
    and     $-16, %rax                # nj rounded down to multiple of 16
    jz      .Lbeta_tail4_setup

.Lbeta_16:
    vmulpd  0(%r10,%rbx,8),  %ymm15, %ymm0
    vmulpd  32(%r10,%rbx,8), %ymm15, %ymm1
    vmulpd  64(%r10,%rbx,8), %ymm15, %ymm2
    vmulpd  96(%r10,%rbx,8), %ymm15, %ymm3
    vmovupd %ymm0, 0(%r10,%rbx,8)
    vmovupd %ymm1, 32(%r10,%rbx,8)
    vmovupd %ymm2, 64(%r10,%rbx,8)
    vmovupd %ymm3, 96(%r10,%rbx,8)
    add     $16, %rbx
    cmp     %rax, %rbx
    jb      .Lbeta_16

.Lbeta_tail4_setup:
    mov     %rsi, %rax
    and     $-4, %rax
    cmp     %rax, %rbx
    jae     .Lbeta_tail1

.Lbeta_4:
    vmulpd  0(%r10,%rbx,8), %ymm15, %ymm0
    vmovupd %ymm0, 0(%r10,%rbx,8)
    add     $4, %rbx
    cmp     %rax, %rbx
    jb      .Lbeta_4

.Lbeta_tail1:
    cmp     %rsi, %rbx
    jae     .Lbeta_next
.Lbeta_1:
    vmulsd  0(%r10,%rbx,8), %xmm15, %xmm0
    vmovsd  %xmm0, 0(%r10,%rbx,8)
    add     $1, %rbx
    cmp     %rsi, %rbx
    jb      .Lbeta_1

.Lbeta_next:
    lea     (%r10,%rsi,8), %r10       # C += nj
    dec     %r11
    jnz     .Lbeta_row

    # ---------------------------------------------------------------
    # Phase 2: C += alpha * A * B   (i, k, j order)
    # ---------------------------------------------------------------
    test    %rdx, %rdx
    jle     .Ldone

    mov     %rcx, %r10                # C row pointer (i-th row)
    mov     %r8,  %r11                # A row pointer (i-th row)
    mov     %rdi, %r12                # i counter

    # precomputed loop bounds for j
    mov     %rsi, %r13
    and     $-16, %r13                # nj16
    mov     %rsi, %r14
    and     $-4,  %r14                # nj4

.Li_loop:
    mov     %r9,  %r15                # B row pointer (k-th row), reset per i
    mov     %rdx, %rbx                # k counter
    xor     %rax, %rax                # k index for A

.Lk_loop:
    # scalar = alpha * A[i][k]
    vmovsd  (%r11,%rax,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm13

    # skip zero multiplier fast path is not required; just compute
    xor     %rcx, %rcx                # j = 0
    test    %r13, %r13
    jz      .Lj_tail4_setup

.Lj_16:
    vmulpd  0(%r15,%rcx,8),  %ymm13, %ymm0
    vmulpd  32(%r15,%rcx,8), %ymm13, %ymm1
    vmulpd  64(%r15,%rcx,8), %ymm13, %ymm2
    vmulpd  96(%r15,%rcx,8), %ymm13, %ymm3
    vaddpd  0(%r10,%rcx,8),  %ymm0, %ymm0
    vaddpd  32(%r10,%rcx,8), %ymm1, %ymm1
    vaddpd  64(%r10,%rcx,8), %ymm2, %ymm2
    vaddpd  96(%r10,%rcx,8), %ymm3, %ymm3
    vmovupd %ymm0, 0(%r10,%rcx,8)
    vmovupd %ymm1, 32(%r10,%rcx,8)
    vmovupd %ymm2, 64(%r10,%rcx,8)
    vmovupd %ymm3, 96(%r10,%rcx,8)
    add     $16, %rcx
    cmp     %r13, %rcx
    jb      .Lj_16

.Lj_tail4_setup:
    cmp     %r14, %rcx
    jae     .Lj_tail1

.Lj_4:
    vmulpd  0(%r15,%rcx,8), %ymm13, %ymm0
    vaddpd  0(%r10,%rcx,8), %ymm0, %ymm0
    vmovupd %ymm0, 0(%r10,%rcx,8)
    add     $4, %rcx
    cmp     %r14, %rcx
    jb      .Lj_4

.Lj_tail1:
    cmp     %rsi, %rcx
    jae     .Lj_done
.Lj_1:
    vmulsd  0(%r15,%rcx,8), %xmm13, %xmm0
    vaddsd  0(%r10,%rcx,8), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r10,%rcx,8)
    add     $1, %rcx
    cmp     %rsi, %rcx
    jb      .Lj_1

.Lj_done:
    lea     (%r15,%rsi,8), %r15       # B += nj  (next k row)
    add     $1, %rax                  # ++k index into A row
    dec     %rbx
    jnz     .Lk_loop

    lea     (%r10,%rsi,8), %r10       # C += nj
    lea     (%r11,%rdx,8), %r11       # A += nk
    dec     %r12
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
