# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# C = alpha*A*B + beta*C, row-major matrices, AVX (no FMA), no AVX-512.
    .text
    .globl gemm
gemm:
    # System V: ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9, alpha=xmm0, beta=xmm1
    push %rbx
    push %r12
    mov %r9, %r12             # r12 = original B (kept for every row i)
    mov %rsi, %rbx            # rbx = nj & -4  (end of the 4-wide vector part)
    and $-4, %rbx
    mov %rsi, %r9
    shl $3, %r9               # r9 = 8*nj (row stride of C and B)
    vbroadcastsd %xmm1, %ymm5 # beta broadcast to 4 lanes; xmm1 stays beta

.Lrow:                        # per row i: rcx = C row, r8 = A row
    # ---- C[i][*] *= beta -------------------------------------------------
    xor %eax, %eax            # j = 0
    cmp %rbx, %rax
    jae .Lbeta_scalar
.Lbeta_vec:                   # vector part: j < rbx, step 4
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    add $4, %rax
    cmp %rbx, %rax
    jb .Lbeta_vec
.Lbeta_scalar:                # scalar part: rbx <= j < nj
    cmp %rsi, %rax
    jae .Lk_init
.Lbeta_scl:
    vmovsd (%rcx,%rax,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    inc %rax
    cmp %rsi, %rax
    jb .Lbeta_scl

.Lk_init:
    # ---- C[i][j] += (alpha*A[i][k]) * B[k][j] for k = 0..nk-1 -------------
    mov %r12, %r10            # r10 = B (row k of B; restart for each row i)
    xor %r11d, %r11d          # k = 0
    jmp .Lk_check
.Lk:
    movsd (%r8,%r11,8), %xmm3 # A[i][k]
    mulsd %xmm0, %xmm3        # s = alpha * A[i][k] (xmm0 stays alpha)
    vbroadcastsd %xmm3, %ymm2 # ymm2 = s in all lanes (xmm2 low lane = s)
    xor %eax, %eax            # j = 0
    cmp %rbx, %rax
    jae .Lk_scalar
.Lk_vec:                      # vector part: j < rbx, step 4
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd (%r10,%rax,8), %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    add $4, %rax
    cmp %rbx, %rax
    jb .Lk_vec
.Lk_scalar:                   # scalar part: rbx <= j < nj
    cmp %rsi, %rax
    jae .Lk_next
.Lk_scl:
    vmovsd (%r10,%rax,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    inc %rax
    cmp %rsi, %rax
    jb .Lk_scl
.Lk_next:
    add %r9, %r10             # advance to row k+1 of B
    inc %r11
.Lk_check:
    cmp %rdx, %r11
    jb .Lk

    # ---- advance to row i+1 ----------------------------------------------
    mov %rdx, %rax
    shl $3, %rax              # 8*nk
    add %rax, %r8             # advance A row
    add %r9, %rcx             # advance C row
    dec %rdi                  # remaining rows
    jnz .Lrow

    pop %r12
    pop %rbx
    vzeroupper
    ret
