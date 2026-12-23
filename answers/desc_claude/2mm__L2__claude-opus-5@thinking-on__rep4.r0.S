/* call-id: 590231
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 *  tmp = alpha * A * B          (ni x nj)
 *  D   = tmp * C + beta * D     (ni x nl)
 *
 * Integer args: ni=rdi, nj=rsi, nk=rdx, nl=rcx, tmp=r8, A=r9
 * Stack args  : B=16(%rbp), C=24(%rbp), D=32(%rbp)
 * FP args     : alpha=xmm0, beta=xmm1
 */

        .text
        .globl  mm2
        .type   mm2,@function

mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $176, %rsp

/* ---- spill all parameters into the frame ------------------------------- */
#define NI      -56(%rbp)
#define NJ      -64(%rbp)
#define NK      -72(%rbp)
#define NL      -80(%rbp)
#define TMPP    -88(%rbp)
#define AP      -96(%rbp)
#define BP      -104(%rbp)
#define CP      -112(%rbp)
#define DP      -120(%rbp)
#define ALPHA   -128(%rbp)
#define BETA    -136(%rbp)

        movq    %rdi, NI
        movq    %rsi, NJ
        movq    %rdx, NK
        movq    %rcx, NL
        movq    %r8,  TMPP
        movq    %r9,  AP
        movq    16(%rbp), %rax
        movq    %rax, BP
        movq    24(%rbp), %rax
        movq    %rax, CP
        movq    32(%rbp), %rax
        movq    %rax, DP
        vmovsd  %xmm0, ALPHA
        vmovsd  %xmm1, BETA

/* ======================================================================== */
/* Phase 1 :  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]                   */
/* ======================================================================== */
        xorq    %r12, %r12              /* i                               */
        movq    TMPP, %r13              /* &tmp[i][0]                      */
        movq    AP,   %r14              /* &A[i][0]                        */

.Lp1_i:
        cmpq    NI, %r12
        jge     .Lp1_done

        /* ---- zero the whole tmp row (nj doubles) ---- */
        movq    NJ, %rcx
        vxorpd  %ymm2, %ymm2, %ymm2
        xorq    %rax, %rax
        movq    %rcx, %rdx
        andq    $-4, %rdx
.Lz4:
        cmpq    %rdx, %rax
        jge     .Lz1
        vmovupd %ymm2, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lz4
.Lz1:
        cmpq    %rcx, %rax
        jge     .Lz_end
        vmovsd  %xmm2, (%r13,%rax,8)
        incq    %rax
        jmp     .Lz1
.Lz_end:

        /* ---- accumulate over k ---- */
        xorq    %rbx, %rbx              /* k                               */
        movq    BP, %r15                /* &B[k][0]                        */
.Lp1_k:
        cmpq    NK, %rbx
        jge     .Lp1_k_done

        vmovsd  (%r14,%rbx,8), %xmm0    /* A[i][k]                         */
        vmulsd  ALPHA, %xmm0, %xmm0     /* a = alpha * A[i][k]             */
        vbroadcastsd %xmm0, %ymm0

        /* tmp_row[j] += a * B_row[j]  for j = 0..nj-1 */
        movq    NJ, %rcx
        xorq    %rax, %rax
        movq    %rcx, %rdx
        andq    $-8, %rdx
.Lp1_j8:
        cmpq    %rdx, %rax
        jge     .Lp1_j4
        vmovupd (%r15,%rax,8),   %ymm1
        vmovupd 32(%r15,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  (%r13,%rax,8),   %ymm1, %ymm1
        vaddpd  32(%r13,%rax,8), %ymm2, %ymm2
        vmovupd %ymm1, (%r13,%rax,8)
        vmovupd %ymm2, 32(%r13,%rax,8)
        addq    $8, %rax
        jmp     .Lp1_j8
.Lp1_j4:
        movq    %rcx, %rdx
        andq    $-4, %rdx
        cmpq    %rdx, %rax
        jge     .Lp1_j1
        vmovupd (%r15,%rax,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%r13,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r13,%rax,8)
        addq    $4, %rax
.Lp1_j1:
        cmpq    %rcx, %rax
        jge     .Lp1_j_end
        vmovsd  (%r15,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r13,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r13,%rax,8)
        incq    %rax
        jmp     .Lp1_j1
.Lp1_j_end:
        leaq    (%r15,%rcx,8), %r15     /* next row of B                   */
        incq    %rbx
        jmp     .Lp1_k

.Lp1_k_done:
        movq    NJ, %rax
        leaq    (%r13,%rax,8), %r13     /* next row of tmp                 */
        movq    NK, %rax
        leaq    (%r14,%rax,8), %r14     /* next row of A                   */
        incq    %r12
        jmp     .Lp1_i
.Lp1_done:

/* ======================================================================== */
/* Phase 2 :  D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]            */
/* ======================================================================== */
        xorq    %r12, %r12              /* i                               */
        movq    TMPP, %r13              /* &tmp[i][0]                      */
        movq    DP,   %r14              /* &D[i][0]                        */

.Lp2_i:
        cmpq    NI, %r12
        jge     .Lp2_done

        /* ---- D row *= beta ---- */
        movq    NL, %rcx
        vbroadcastsd BETA, %ymm3
        xorq    %rax, %rax
        movq    %rcx, %rdx
        andq    $-8, %rdx
.Ls8:
        cmpq    %rdx, %rax
        jge     .Ls4
        vmovupd (%r14,%rax,8),   %ymm1
        vmovupd 32(%r14,%rax,8), %ymm2
        vmulpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm1, (%r14,%rax,8)
        vmovupd %ymm2, 32(%r14,%rax,8)
        addq    $8, %rax
        jmp     .Ls8
.Ls4:
        movq    %rcx, %rdx
        andq    $-4, %rdx
        cmpq    %rdx, %rax
        jge     .Ls1
        vmovupd (%r14,%rax,8), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm1, (%r14,%rax,8)
        addq    $4, %rax
.Ls1:
        cmpq    %rcx, %rax
        jge     .Ls_end
        vmovsd  (%r14,%rax,8), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vmovsd  %xmm1, (%r14,%rax,8)
        incq    %rax
        jmp     .Ls1
.Ls_end:

        /* ---- accumulate over j ---- */
        xorq    %rbx, %rbx              /* j                               */
        movq    CP, %r15                /* &C[j][0]                        */
.Lp2_j:
        cmpq    NJ, %rbx
        jge     .Lp2_j_done

        vbroadcastsd (%r13,%rbx,8), %ymm0       /* t = tmp[i][j]           */

        movq    NL, %rcx
        xorq    %rax, %rax
        movq    %rcx, %rdx
        andq    $-8, %rdx
.Lp2_l8:
        cmpq    %rdx, %rax
        jge     .Lp2_l4
        vmovupd (%r15,%rax,8),   %ymm1
        vmovupd 32(%r15,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  (%r14,%rax,8),   %ymm1, %ymm1
        vaddpd  32(%r14,%rax,8), %ymm2, %ymm2
        vmovupd %ymm1, (%r14,%rax,8)
        vmovupd %ymm2, 32(%r14,%rax,8)
        addq    $8, %rax
        jmp     .Lp2_l8
.Lp2_l4:
        movq    %rcx, %rdx
        andq    $-4, %rdx
        cmpq    %rdx, %rax
        jge     .Lp2_l1
        vmovupd (%r15,%rax,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%r14,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r14,%rax,8)
        addq    $4, %rax
.Lp2_l1:
        cmpq    %rcx, %rax
        jge     .Lp2_l_end
        vmovsd  (%r15,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r14,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r14,%rax,8)
        incq    %rax
        jmp     .Lp2_l1
.Lp2_l_end:
        leaq    (%r15,%rcx,8), %r15     /* next row of C                   */
        incq    %rbx
        jmp     .Lp2_j

.Lp2_j_done:
        movq    NJ, %rax
        leaq    (%r13,%rax,8), %r13     /* next row of tmp                 */
        movq    NL, %rax
        leaq    (%r14,%rax,8), %r14     /* next row of D                   */
        incq    %r12
        jmp     .Lp2_i
.Lp2_done:

        vzeroupper
        addq    $176, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
