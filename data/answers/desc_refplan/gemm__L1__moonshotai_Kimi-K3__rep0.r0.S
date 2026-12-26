/* void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V:   rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
 *             xmm0=alpha, xmm1=beta
 * Row-major:  element (i,j) of a matrix with c columns is at i*c+j.
 *
 * rbx (callee-saved) = nj & -4, end of the 4-wide vector part.
 * r11 = k, r10 = &B[k][0], rax = j.
 * ymm5 = beta broadcast; xmm2/ymm2 = s = alpha*A[i][k]; ymm3,ymm4 temps.
 */
    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx               /* rbx = nj & -4 */
    vbroadcastsd %xmm1, %ymm5       /* ymm5 = {beta,beta,beta,beta} */

.Lrow:
    /* ---- scale current C row by beta ---- */
    xorq    %rax, %rax              /* j = 0 */
.Lscal_vec:
    cmpq    %rbx, %rax
    jge     .Lscal_vec_done
    vmovupd (%rcx, %rax, 8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx, %rax, 8)
    addq    $4, %rax
    jmp     .Lscal_vec
.Lscal_vec_done:
.Lscal_scal:
    cmpq    %rsi, %rax
    jge     .Lscal_done
    vmulsd  (%rcx, %rax, 8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx, %rax, 8)
    incq    %rax
    jmp     .Lscal_scal
.Lscal_done:

    /* ---- for k = 0 .. nk-1: C[i][:] += alpha*A[i][k]*B[k][:] ---- */
    xorq    %r11, %r11              /* k = 0 */
    movq    %r9, %r10               /* r10 = &B[0][0] */
.Lkloop:
    cmpq    %rdx, %r11
    jge     .Lkdone
    vmulsd  (%r8, %r11, 8), %xmm0, %xmm2   /* xmm2 = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2              /* ymm2 = s x4 */
    xorq    %rax, %rax              /* j = 0 */
.Lkvec:
    cmpq    %rbx, %rax
    jge     .Lkvec_done
    vmovupd (%rcx, %rax, 8), %ymm3
    vmulpd  (%r10, %rax, 8), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx, %rax, 8)
    addq    $4, %rax
    jmp     .Lkvec
.Lkvec_done:
.Lkscal:
    cmpq    %rsi, %rax
    jge     .Lkscal_done
    vmulsd  (%r10, %rax, 8), %xmm2, %xmm3
    vaddsd  (%rcx, %rax, 8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx, %rax, 8)
    incq    %rax
    jmp     .Lkscal
.Lkscal_done:
    incq    %r11                    /* k++ */
    leaq    (%r10, %rsi, 8), %r10   /* r10 = &B[k][0] */
    jmp     .Lkloop
.Lkdone:

    leaq    (%rcx, %rsi, 8), %rcx   /* next row of C */
    leaq    (%r8, %rdx, 8), %r8     /* next row of A */
    decq    %rdi                    /* rows remaining -- */
    jnz     .Lrow

    popq    %rbx
    vzeroupper
    ret
    .size gemm, .-gemm
