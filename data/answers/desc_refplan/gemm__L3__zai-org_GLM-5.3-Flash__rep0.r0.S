# void gemm(long ni, long nj, long nk, double alpha, double beta,
#            double *C, const double *A, const double *B)
#
# C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*B[k][j]
#
# System V registers on entry:
#   ni = rdi, nj = rsi, nk = rdx, C = rcx, A = r8, B = r9
#   alpha = xmm0, beta = xmm1
#
# Register usage:
#   rdi - remaining row count (ni down to 0)
#   rsi - nj (kept intact)
#   rdx - nk (kept intact)
#   rbx - nj & -4 (end of vector part over columns) [callee-saved]
#   rcx - current row of C, advances by 8*nj per row
#   r8  - current row of A, advances by 8*nk per row
#   r9  - B (base, kept intact)
#   r10 - row k of B, advances by 8*nj per k
#   r11 - k
#   rax - column index j
#   ymm5 - beta broadcast to 4 lanes
#   ymm2 - alpha*A[i][k] broadcast to 4 lanes
#   ymm3 - temp
#   xmm0 - alpha (kept intact), xmm1 - beta (kept intact), xmm2/xmm3 temps

    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq %rbx
    movq  %rsi, %rbx
    andq  $-4, %rbx                 # rbx = nj rounded down to multiple of 4
    vbroadcastsd %xmm1, %ymm5       # ymm5 = {beta, beta, beta, beta}

.Lrow:                              # loop over rows i
    # ---- C[i][j] *= beta ----
    xorq  %rax, %rax                # j = 0
.Lscale_vec:
    cmpq  %rbx, %rax
    jae   .Lscale_scl
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq  $4, %rax
    jmp   .Lscale_vec
.Lscale_scl:
    cmpq  %rsi, %rax
    jae   .Lscale_done
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq  %rax
    jmp   .Lscale_scl
.Lscale_done:

    # ---- C[i][j] += alpha*A[i][k]*B[k][j] for all k ----
    movq  %r9, %r10                 # r10 = row k of B
    xorq  %r11, %r11                # k = 0
.Lkloop:
    cmpq  %rdx, %r11
    jae   .Lrowdone
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2   # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2             # ymm2 = {s, s, s, s}
    xorq  %rax, %rax                # j = 0
.Lkvec:
    cmpq  %rbx, %rax
    jae   .Lkscl
    vmulpd  (%r10,%rax,8), %ymm2, %ymm3  # s * B[k][j..j+3]
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3  # += C[i][j..j+3]
    vmovupd %ymm3, (%rcx,%rax,8)
    addq  $4, %rax
    jmp   .Lkvec
.Lkscl:
    cmpq  %rsi, %rax
    jae   .Lkscl_next
    vmulsd  (%r10,%rax,8), %xmm2, %xmm3  # s * B[k][j] (low lane of xmm2 = s)
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3  # += C[i][j]
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq  %rax
    jmp   .Lkscl
.Lkscl_next:
    leaq  (%r10,%rsi,8), %r10       # next row of B
    incq  %r11
    jmp   .Lkloop
.Lrowdone:
    leaq  (%rcx,%rsi,8), %rcx       # next row of C
    leaq  (%r8,%rdx,8), %r8         # next row of A
    decq  %rdi
    jne   .Lrow

    vzeroupper
    popq  %rbx
    ret
    .size gemm, .-gemm
