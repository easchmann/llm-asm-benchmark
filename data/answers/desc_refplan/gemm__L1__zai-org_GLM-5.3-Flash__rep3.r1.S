# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V args:
#   rdi = ni (row counter), rsi = nj -> swapped with r9 (rsi holds B afterwards),
#   rdx = nk, rcx = current row of C, r8 = current row of A,
#   xmm0 = alpha, xmm1 = beta
# Internal:
#   rbx = nj & -4 (end of vector part), callee-saved
#   r9  = nj, r10 = current row of B, r11 = k, rax = column index j
#   ymm2 = broadcast of s = alpha * A[i][k]  (xmm2 low lane == s, kept intact)
#   ymm3/ymm4 = temporaries,
#   ymm5 = beta broadcast, xmm0/xmm1 preserved for the scalar tails
# Note: the scalar tail of the update loop must use %xmm2 (the broadcast),
# because %xmm4's low lane is clobbered by the vector loop's temporaries.
    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq %rbx
    xchgq %rsi, %r9            /* rsi = B, r9 = nj */
    movq  %r9, %rbx
    andq  $-4, %rbx            /* rbx = nj & -4 */
    vbroadcastsd %xmm1, %ymm5  /* ymm5 = beta in four lanes */

.Lrow:
    /* ---------- scale row of C by beta: C[i][j] <- beta * C[i][j] ---------- */
    xorl %eax, %eax
.Lscale_vec:
    cmpq  %rbx, %rax
    jae   .Lscale_scalar
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq  $4, %rax
    jmp   .Lscale_vec
.Lscale_scalar:
    cmpq  %r9, %rax
    jae   .Lk_init
    vmovsd (%rcx,%rax,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    incq  %rax
    jmp   .Lscale_scalar

.Lk_init:
    movq  %rsi, %r10           /* r10 = start of row k of B */
    xorl  %r11d, %r11d
.Lk_loop:
    cmpq  %rdx, %r11
    jae   .Lk_done

    /* s = alpha * A[i][k]; broadcast to ymm2. xmm0 (alpha) is preserved. */
    vmovsd %xmm0, %xmm4, %xmm4
    vmulsd (%r8,%r11,8), %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm2  /* ymm2 = s in all four lanes; xmm2 low == s */

    xorl  %eax, %eax
.Lupd_vec:
    cmpq  %rbx, %rax
    jae   .Lupd_scalar
    /* C[i][j..j+3] += s * B[k][j..j+3] */
    vmovupd (%rcx,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq  $4, %rax
    jmp   .Lupd_vec
.Lupd_scalar:
    cmpq  %r9, %rax
    jae   .Lupd_done
    /* C[i][j] += s * B[k][j]   (s is the low lane of the intact ymm2) */
    vmovsd (%r10,%rax,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    incq  %rax
    jmp   .Lupd_scalar

.Lupd_done:
    leaq (%r10,%r9,8), %r10    /* advance B row by 8*nj */
    incq %r11
    jmp  .Lk_loop

.Lk_done:
    leaq (%rcx,%r9,8), %rcx    /* advance C row by 8*nj */
    leaq (%r8,%rdx,8), %r8     /* advance A row by 8*nk */
    decq %rdi
    jnz  .Lrow

    popq %rbx
    vzeroupper
    ret
    .size gemm, .-gemm
