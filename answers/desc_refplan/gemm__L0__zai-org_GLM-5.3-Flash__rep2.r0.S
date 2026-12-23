# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64:  ni=rdi  nj=rsi  nk=rdx  C=rcx  A=r8  B=r9
#                  alpha=xmm0  beta=xmm1
#
# Computes, row by row of C:
#   C[i*p+j] *= beta
#   C[i*p+j] += alpha * A[i*n+k] * B[k*p+j]   for all k (accumulated in order)
#
# Uses AVX (256-bit) plus vbroadcastsd (AVX2). No FMA, no AVX-512.

    .text
    .globl gemm
gemm:
    push %rbx                       # callee-saved, holds vector bound (nj & -4)
    vbroadcastsd %xmm1, %ymm5       # ymm5 = {beta,beta,beta,beta}

.Lrow_loop:                         # per row i of C
    # rbx = number of columns handled by the vector part = nj & -4
    mov %rsi, %rbx
    and $-4, %rbx

    # ---- vector part of C[i][j] *= beta : j = 0..rbx-1 step 4 ----
    xor %eax, %eax
.Lscale_vec:
    cmp %rbx, %rax
    jae .Lscale_scalar
    vmulpd (%rcx,%rax,8), %ymm5, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    add $4, %rax
    jmp .Lscale_vec

    # ---- scalar tail of C[i][j] *= beta : j = rbx..nj-1 ----
.Lscale_scalar:
    cmp %rsi, %rax
    jae .Lscale_done
    vmulsd (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    inc %rax
    jmp .Lscale_scalar

.Lscale_done:
    # ---- k loop ----
    xor %r11d, %r11d                # k = 0
    mov %r9, %r10                   # r10 -> row k of B (row 0 initially)

.Lk_loop:
    cmp %rdx, %r11                  # k < nk ?
    jae .Lrow_done

    # s = alpha * A[i][k], broadcast to 4 lanes
    vmulsd (%r8,%r11,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2       # ymm2 = {s,s,s,s}

    # ---- vector part: j = 0..rbx-1 step 4 ----
    xor %eax, %eax
.Lj_vec:
    cmp %rbx, %rax
    jae .Lj_scalar
    vmovupd (%rcx,%rax,8), %ymm4                    # c = C[i][j..j+3]
    vmulpd (%r10,%rax,8), %ymm2, %ymm3              # s * B[k][j..j+3]
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    add $4, %rax
    jmp .Lj_vec

    # ---- scalar tail: j = rbx..nj-1 ----
.Lj_scalar:
    cmp %rsi, %rax
    jae .Lk_next
    vmulsd (%r10,%rax,8), %xmm2, %xmm3              # s * B[k][j]
    vaddsd (%rcx,%rax,8), %xmm3, %xmm3              # + C[i][j]
    vmovsd %xmm3, (%rcx,%rax,8)
    inc %rax
    jmp .Lj_scalar

.Lk_next:
    inc %r11
    lea (%r10,%rsi,8), %r10         # advance to row k+1 of B
    jmp .Lk_loop

.Lrow_done:
    lea (%rcx,%rsi,8), %rcx         # advance to the next row of C
    lea (%r8,%rdx,8), %r8           # advance to the next row of A
    dec %rdi
    jnz .Lrow_loop

    pop %rbx
    vzeroupper
    ret
