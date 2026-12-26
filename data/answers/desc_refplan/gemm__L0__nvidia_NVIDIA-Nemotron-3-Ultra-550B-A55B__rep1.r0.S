/* gemm.S: Matrix-matrix multiplication C = beta*C + alpha*A*B
 * 
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * A: ni x nk (row-major), B: nk x nj (row-major), C: ni x nj (row-major, in/out)
 * ni, nj, nk >= 1. No overlapping arrays.
 * Uses AVX (256-bit) for vectorization, no FMA.
 * System V AMD64 ABI.
 */

#include <asm/asm.h>  // For .globl, .type, etc. if needed, but plain assembly works.

.globl gemm
.type gemm, @function

gemm:
    pushq   %rbx                    # rbx is callee-saved

    /* Arguments:
       rdi = ni, rsi = nj, rdx = nk
       xmm0 = alpha, xmm1 = beta
       rcx = C, r8 = A, r9 = B
    */

    /* rbx = nj & -4 (end of vectorizable column range) */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* Broadcast beta to ymm5 for vector scaling */
    vbroadcastsd %xmm1, %ymm5       # ymm5 = {beta, beta, beta, beta}

    /* Outer loop over rows i (rdi = ni) */
    testq   %rdi, %rdi
    jz      .Lend_rows

.Lrow_loop:
    /* Scale row i of C by beta */
    /* Vector part: j = 0 .. rbx-1 step 4 */
    xorq    %rax, %rax              # j = 0
    cmpq    %rbx, %rax
    jge     .Lscalar_beta

.Lvector_beta:
    vmovupd (%rcx,%rax,8), %ymm3    # load 4 doubles from C
    vmulpd  %ymm5, %ymm3, %ymm3     # multiply by beta
    vmovupd %ymm3, (%rcx,%rax,8)    # store back
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvector_beta

    /* Scalar part: j = rbx .. nj-1 */
.Lscalar_beta:
    cmpq    %rsi, %rax
    jge     .Lbeta_done

.Lscalar_beta_loop:
    vmovsd  (%rcx,%rax,8), %xmm3    # load C[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3     # multiply by beta (xmm1)
    vmovsd  %xmm3, (%rcx,%rax,8)    # store back
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_beta_loop

.Lbeta_done:
    /* Inner loop over k */
    movq    %r9, %r10               # r10 = pointer to current row of B (starts at B)
    xorq    %r11, %r11              # k = 0
    testq   %rdx, %rdx
    jz      .Lk_done

.Lk_loop:
    /* s = alpha * A[i][k] */
    vmovsd  (%r8,%r11,8), %xmm2     # load A[i][k]
    vmulsd  %xmm0, %xmm2, %xmm2     # multiply by alpha (xmm0)
    vbroadcastsd %xmm2, %ymm2       # broadcast to ymm2

    /* Vector part over j */
    xorq    %rax, %rax              # j = 0
    cmpq    %rbx, %rax
    jge     .Lscalar_k

.Lvector_k:
    vmovupd (%r10,%rax,8), %ymm3    # load B[k][j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm3     # multiply by s
    vmovupd (%rcx,%rax,8), %ymm4    # load C[i][j..j+3]
    vaddpd  %ymm3, %ymm4, %ymm4     # accumulate
    vmovupd %ymm4, (%rcx,%rax,8)    # store back
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lvector_k

    /* Scalar part over j */
.Lscalar_k:
    cmpq    %rsi, %rax
    jge     .Lscalar_k_done

.Lscalar_k_loop:
    vmovsd  (%r10,%rax,8), %xmm3    # load B[k][j]
    vmulsd  %xmm2, %xmm3, %xmm3     # multiply by s
    vmovsd  (%rcx,%rax,8), %xmm4    # load C[i][j]
    vaddsd  %xmm3, %xmm4, %xmm4     # accumulate
    vmovsd  %xmm4, (%rcx,%rax,8)    # store back
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscalar_k_loop

.Lscalar_k_done:
    /* Advance to next row of B: r10 += 8 * nj */
    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    cmpq    %rdx, %r11
    jl      .Lk_loop

.Lk_done:
    /* Advance to next row of C and A */
    leaq    (%rcx,%rsi,8), %rcx     # C += 8 * nj
    leaq    (%r8,%rdx,8), %r8       # A += 8 * nk
    decq    %rdi
    jnz     .Lrow_loop

.Lend_rows:
    popq    %rbx
    vzeroupper
    ret

.size gemm, .-gemm
