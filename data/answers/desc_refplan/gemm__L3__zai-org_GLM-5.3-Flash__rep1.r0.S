# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C += alpha * A * B + (beta scaled)... computes C = beta*C + alpha*A*B
# A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
#
# System V: ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9, alpha=xmm0, beta=xmm1

    .text
    .globl gemm
    .type gemm, @function

gemm:
    push %rbx                       # callee-saved

    mov  %rsi, %rbx
    and  $-4, %rbx                  # rbx = nj & -4  (end of vector part over columns)
    vbroadcastsd %xmm1, %ymm5       # ymm5 = beta broadcast to 4 lanes

.Lrow_loop:                         # rdi = remaining rows, rcx = current C row, r8 = current A row

    # ---- scale current row of C by beta : C[i][j] *= beta ----
    xor  %eax, %eax                 # j = 0
.Lbeta_vec:
    cmp  %rbx, %rax
    jae  .Lbeta_scal
    vmovups (%rcx,%rax,8), %ymm4
    vmulpd  %ymm5, %ymm4, %ymm4
    vmovups %ymm4, (%rcx,%rax,8)
    add  $4, %rax
    jmp  .Lbeta_vec
.Lbeta_scal:
    cmp  %rsi, %rax                 # j < nj ?
    jae  .Lbeta_done
    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    inc  %rax
    jmp  .Lbeta_scal
.Lbeta_done:

    # ---- for each k: C[i][*] += (alpha * A[i][k]) * B[k][*] ----
    xor  %r11d, %r11d               # k = 0
    mov  %r9, %r10                  # r10 = row k of B
.Lk_loop:
    cmp  %rdx, %r11                 # k < nk ?
    jae  .Lrow_end
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2      # s = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2
    xor  %eax, %eax                 # j = 0
.Laxpy_vec:
    cmp  %rbx, %rax
    jae  .Laxpy_scal
    vmovups (%rcx,%rax,8), %ymm3            # C[i][j..j+3]
    vmulpd  (%r10,%rax,8), %ymm2, %ymm4     # s * B[k][j..j+3]
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovups %ymm3, (%rcx,%rax,8)
    add  $4, %rax
    jmp  .Laxpy_vec
.Laxpy_scal:
    cmp  %rsi, %rax                 # j < nj ?
    jae  .Lk_next
    vmulsd  (%r10,%rax,8), %xmm2, %xmm3     # s * B[k][j]
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3     # + C[i][j]
    vmovsd  %xmm3, (%rcx,%rax,8)
    inc  %rax
    jmp  .Laxpy_scal
.Lk_next:
    lea  (%r10,%rsi,8), %r10        # advance to row k+1 of B
    inc  %r11
    jmp  .Lk_loop

.Lrow_end:
    lea  (%rcx,%rsi,8), %rcx        # advance to next row of C
    lea  (%r8,%rdx,8), %r8          # advance to next row of A
    dec  %rdi
    jnz  .Lrow_loop

    pop  %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
