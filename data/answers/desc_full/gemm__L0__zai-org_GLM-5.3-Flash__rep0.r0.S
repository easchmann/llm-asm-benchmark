# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C[i*nj+j] *= beta
# C[i*nj+j] += alpha * A[i*nk+k] * B[k*nj+j]
#
# System V AMD64: ni=rdi, nj=rsi, nk=rdx, alpha=xmm0, beta=xmm1,
#                 C=rcx, A=r8, B=r9

    .text
    .globl gemm
    .type  gemm, @function
gemm:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14

    # r12 = nj rounded down to a multiple of 4 (vector part length)
    movq   %rsi, %r12
    andq   $-4, %r12

    vbroadcastsd %xmm0, %ymm8        # alpha broadcast
    vbroadcastsd %xmm1, %ymm9        # beta broadcast

    movq   %r8, %rbx                 # rbx = A row base (byte ptr)
    movq   %rcx, %r11                # r11 = C row base (byte ptr) [caller-saved]

    xorl   %r10d, %r10d              # i = 0

.Li_loop:                            # ---- for each row i ----
    # --- C row (i,:) *= beta ---
    xorl   %eax, %eax                # j = 0
.Lscale_vec:
    cmpq   %r12, %rax
    jae    .Lscale_tail
    vmovupd (%r11,%rax,8), %ymm2
    vmulpd  %ymm9, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq   $4, %rax
    jmp    .Lscale_vec
.Lscale_tail:
    cmpq   %rsi, %rax
    jae    .Lk_start
    vmulsd  (%r11,%rax,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq   %rax
    jmp    .Lscale_tail

.Lk_start:
    xorl   %r13d, %r13d              # k = 0
    movq   %r9, %r14                 # r14 = B row base (byte ptr) [caller-saved]

.Lk_loop:                            # ---- for each k ----
    cmpq   %rdx, %r13
    jae    .Lnext_i

    # xmm3 = alpha * A[i*nk + k], broadcast to ymm3
    vmulsd  (%rbx,%r13,8), %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm3

    # --- C row (i,:) += alpha*A[i,k] * B row (k,:) ---
    xorl   %eax, %eax                # j = 0
.Lj_vec:
    cmpq   %r12, %rax
    jae    .Lj_tail
    vmovupd    (%r11,%rax,8), %ymm4      # load C[i,j..j+3]
    vfmadd231pd (%r14,%rax,8), %ymm3, %ymm4   # += alpha*aik * B[k,j..j+3]
    vmovupd    %ymm4, (%r11,%rax,8)
    addq   $4, %rax
    jmp    .Lj_vec
.Lj_tail:
    cmpq   %rsi, %rax
    jae    .Lk_next
    vmovsd     (%r11,%rax,8), %xmm4      # load C[i,j]
    vfmadd231sd (%r14,%rax,8), %xmm3, %xmm4   # += alpha*aik * B[k,j]
    vmovsd     %xmm4, (%r11,%rax,8)
    incq   %rax
    jmp    .Lj_tail

.Lk_next:
    leaq   (%r14,%rsi,8), %r14       # advance B row pointer by nj
    incq   %r13
    jmp    .Lk_loop

.Lnext_i:
    leaq   (%rbx,%rdx,8), %rbx       # advance A row pointer by nk
    leaq   (%r11,%rsi,8), %r11       # advance C row pointer by nj
    incq   %r10
    cmpq   %rdi, %r10
    jb     .Li_loop

    vzeroupper
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size gemm, .-gemm
