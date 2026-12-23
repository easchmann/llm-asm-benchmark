    .text
    .globl gemm
    .type   gemm, @function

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

    # Trivial size checks (sizes are >= 1 per contract, but be safe)
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14          # ymm14 = alpha x4
    vbroadcastsd %xmm1, %ymm15          # ymm15 = beta  x4

    # Byte strides
    mov     %rsi, %r10
    shl     $3, %r10                    # r10 = nj*8  (row stride of C and B)
    mov     %rdx, %r11
    shl     $3, %r11                    # r11 = nk*8  (row stride of A)

    mov     %rdi, %r12                  # r12 = i counter (rows remaining)
    mov     %rcx, %r13                  # r13 = C row pointer
    mov     %r8,  %r14                  # r14 = A row pointer

# =====================================================================
#   for each row i
# =====================================================================
.Lrow_loop:

    # -----------------------------------------------------------------
    # Step 1: C[i][:] *= beta
    # -----------------------------------------------------------------
    mov     %r13, %rax                  # rax = &C[i][0]
    mov     %rsi, %rbx                  # rbx = j remaining

    cmp     $16, %rbx
    jl      .Lbeta_tail4

.Lbeta_loop16:
    vmulpd  0(%rax),   %ymm15, %ymm0
    vmulpd  32(%rax),  %ymm15, %ymm1
    vmulpd  64(%rax),  %ymm15, %ymm2
    vmulpd  96(%rax),  %ymm15, %ymm3
    vmovupd %ymm0, 0(%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, 64(%rax)
    vmovupd %ymm3, 96(%rax)
    add     $128, %rax
    sub     $16, %rbx
    cmp     $16, %rbx
    jge     .Lbeta_loop16

.Lbeta_tail4:
    cmp     $4, %rbx
    jl      .Lbeta_tail1
.Lbeta_loop4:
    vmulpd  0(%rax), %ymm15, %ymm0
    vmovupd %ymm0, 0(%rax)
    add     $32, %rax
    sub     $4, %rbx
    cmp     $4, %rbx
    jge     .Lbeta_loop4

.Lbeta_tail1:
    test    %rbx, %rbx
    jle     .Lbeta_done
.Lbeta_loop1:
    vmovsd  0(%rax), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rax)
    add     $8, %rax
    dec     %rbx
    jnz     .Lbeta_loop1

.Lbeta_done:

    # -----------------------------------------------------------------
    # Step 2: for k = 0..nk-1:  C[i][:] += (alpha*A[i][k]) * B[k][:]
    # -----------------------------------------------------------------
    test    %rdx, %rdx
    jle     .Lnext_row

    mov     %rdx, %r15                  # r15 = k remaining
    mov     %r9,  %rdi                  # rdi = &B[k][0]  (rdi free now; ni kept in r12)
    xor     %rbx, %rbx                  # rbx = k index offset into A row (bytes)

.Lk_loop:
    # scalar a = alpha * A[i][k]
    vmovsd  (%r14,%rbx), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm13          # ymm13 = a x4

    mov     %r13, %rax                  # rax = &C[i][0]
    mov     %rdi, %r8                   # r8  = &B[k][0]
    mov     %rsi, %rcx                  # rcx = j remaining

    cmp     $16, %rcx
    jl      .Lj_tail4

.Lj_loop16:
    vmulpd  0(%r8),   %ymm13, %ymm0
    vmulpd  32(%r8),  %ymm13, %ymm1
    vmulpd  64(%r8),  %ymm13, %ymm2
    vmulpd  96(%r8),  %ymm13, %ymm3
    vaddpd  0(%rax),  %ymm0,  %ymm0
    vaddpd  32(%rax), %ymm1,  %ymm1
    vaddpd  64(%rax), %ymm2,  %ymm2
    vaddpd  96(%rax), %ymm3,  %ymm3
    vmovupd %ymm0, 0(%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, 64(%rax)
    vmovupd %ymm3, 96(%rax)
    add     $128, %r8
    add     $128, %rax
    sub     $16, %rcx
    cmp     $16, %rcx
    jge     .Lj_loop16

.Lj_tail4:
    cmp     $4, %rcx
    jl      .Lj_tail1
.Lj_loop4:
    vmulpd  0(%r8),  %ymm13, %ymm0
    vaddpd  0(%rax), %ymm0,  %ymm0
    vmovupd %ymm0, 0(%rax)
    add     $32, %r8
    add     $32, %rax
    sub     $4, %rcx
    cmp     $4, %rcx
    jge     .Lj_loop4

.Lj_tail1:
    test    %rcx, %rcx
    jle     .Lj_done
.Lj_loop1:
    vmovsd  0(%r8),  %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vaddsd  0(%rax), %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rax)
    add     $8, %r8
    add     $8, %rax
    dec     %rcx
    jnz     .Lj_loop1

.Lj_done:
    add     $8,   %rbx                  # next k element in A row
    add     %r10, %rdi                  # next row of B
    dec     %r15
    jnz     .Lk_loop

.Lnext_row:
    add     %r10, %r13                  # C += nj
    add     %r11, %r14                  # A += nk
    dec     %r12
    jnz     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
