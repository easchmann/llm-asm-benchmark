/* mm2.S - AVX2 implementation of the double-precision matrix multiply chain
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 * Computes:
 *   tmp = alpha * A * B        (A: ni x nk, B: nk x nj)
 *   D   = beta * D + tmp * C   (tmp: ni x nj, C: nj x nl, D: ni x nl)
 *
 * All matrices are row-major.  Sizes are runtime values >= 1.
 * No arrays overlap.  tmp is scratch space.
 */
#include <asm.h>          // for ENTRY, END, etc. if needed; plain .S works too.

.text
.align 16
.globl mm2
.type mm2, @function

mm2:
    /* ---------- prologue: save callee-saved registers ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- load stack arguments (B, C, D) ---------- */
    movq    56(%rsp), %r10          # B
    movq    64(%rsp), %r11          # C
    movq    72(%rsp), %r12          # D

    /* ---------- broadcast alpha and beta to YMM registers ---------- */
    vbroadcastsd %xmm0, %ymm0       # ymm0 = alpha (4 copies)
    vbroadcastsd %xmm1, %ymm3       # ymm3 = beta  (4 copies)

    /* ---------- Phase 1: tmp = alpha * A * B ---------- */
    /* Registers:
     *   rdi = ni,  rsi = nj,  rdx = nk,  rcx = nl
     *   r8  = tmp_stride (8*nj),  r9  = nj & -4
     *   r10 = B base,  r11 = A_stride (8*nk),  r12 = D base (unused here)
     *   rbx = i,  r13 = tmp row ptr,  r14 = A row ptr
     *   rbp = k,  r15 = B row ptr,  rax = j
     */
    movq    %r8, %r13               # r13 = tmp base
    movq    %r9, %r14               # r14 = A base

    movq    %rsi, %r8
    salq    $3, %r8                 # r8 = 8*nj  (tmp_stride = B_stride)

    movq    %rsi, %r9
    andq    $-4, %r9                # r9 = nj_rounded

    movq    %rdx, %r11
    salq    $3, %r11                # r11 = 8*nk (A_stride)

    vxorpd  %ymm4, %ymm4, %ymm4     # ymm4 = 0

    xorq    %rbx, %rbx              # i = 0
.L_i_loop_1:
    /* zero the current tmp row (ni x nj) */
    xorq    %rax, %rax              # j = 0
    testq   %r9, %r9
    jz      .L_zero_scalar_1
.L_zero_vec_1:
    vmovupd %ymm4, (%r13, %rax, 8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .L_zero_vec_1
.L_zero_scalar_1:
    cmpq    %rsi, %rax
    jge     .L_zero_done_1
.L_zero_scalar_loop_1:
    vmovsd  %xmm4, (%r13, %rax, 8)
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .L_zero_scalar_loop_1
.L_zero_done_1:

    /* k loop */
    xorq    %rbp, %rbp              # k = 0
    movq    %r10, %r15              # r15 = B row ptr (starts at B base)
.L_k_loop:
    /* s = alpha * A[i][k] */
    vmovsd  (%r14), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2     # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2       # ymm2 = broadcast(s)

    /* j vector loop */
    xorq    %rax, %rax
    testq   %r9, %r9
    jz      .L_j_scalar_1
.L_j_vec_1:
    vmovupd (%r15, %rax, 8), %ymm4          # load B[k][j:j+3]
    vmulpd  %ymm2, %ymm4, %ymm4             # multiply by s
    vaddpd  (%r13, %rax, 8), %ymm4, %ymm4   # add tmp[i][j:j+3]
    vmovupd %ymm4, (%r13, %rax, 8)          # store back
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .L_j_vec_1
.L_j_scalar_1:
    cmpq    %rsi, %rax
    jge     .L_j_done_1
.L_j_scalar_loop_1:
    vmovsd  (%r15, %rax, 8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r13, %rax, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13, %rax, 8)
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .L_j_scalar_loop_1
.L_j_done_1:

    /* next k */
    addq    $8, %r14                # A row ptr += 8 (next element in row)
    addq    %r8, %r15               # B row ptr += B_stride (next row)
    addq    $1, %rbp
    cmpq    %rdx, %rbp
    jl      .L_k_loop

    /* next i */
    addq    %r8, %r13               # tmp row ptr += tmp_stride
    addq    %r11, %r14              # A row ptr += A_stride
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .L_i_loop_1

    /* ---------- Phase 2: D = beta * D + tmp * C ---------- */
    /* Recover tmp base = r13 - ni * tmp_stride */
    movq    %rdi, %rax
    imulq   %r8, %rax               # rax = ni * tmp_stride
    subq    %rax, %r13              # r13 = tmp base

    movq    %r12, %r14              # r14 = D row ptr (D base)
    movq    64(%rsp), %r11          # r11 = C base

    movq    %rcx, %r9
    andq    $-4, %r9                # r9 = nl_rounded

    movq    %rcx, %r10
    salq    $3, %r10                # r10 = 8*nl (D_stride = C_stride)

    xorq    %rbx, %rbx              # i = 0
.L_i_loop_2:
    /* scale current D row by beta */
    xorq    %rax, %rax
    testq   %r9, %r9
    jz      .L_scale_scalar_2
.L_scale_vec_2:
    vmovupd (%r14, %rax, 8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14, %rax, 8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .L_scale_vec_2
.L_scale_scalar_2:
    cmpq    %rcx, %rax
    jge     .L_scale_done_2
.L_scale_scalar_loop_2:
    vmovsd  (%r14, %rax, 8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14, %rax, 8)
    addq    $1, %rax
    cmpq    %rcx, %rax
    jl      .L_scale_scalar_loop_2
.L_scale_done_2:

    /* j loop (over columns of tmp / rows of C) */
    xorq    %rbp, %rbp              # j = 0
    movq    %r11, %r15              # r15 = C row ptr (C base)
.L_j_loop_2:
    /* broadcast tmp[i][j] */
    vmovsd  (%r13), %xmm2
    vbroadcastsd %xmm2, %ymm2       # ymm2 = tmp[i][j]

    /* l vector loop */
    xorq    %rax, %rax
    testq   %r9, %r9
    jz      .L_l_scalar_2
.L_l_vec_2:
    vmovupd (%r15, %rax, 8), %ymm4          # load C[j][l:l+3]
    vmulpd  %ymm2, %ymm4, %ymm4             # multiply by tmp[i][j]
    vaddpd  (%r14, %rax, 8), %ymm4, %ymm4   # add D[i][l:l+3]
    vmovupd %ymm4, (%r14, %rax, 8)          # store back
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .L_l_vec_2
.L_l_scalar_2:
    cmpq    %rcx, %rax
    jge     .L_l_done_2
.L_l_scalar_loop_2:
    vmovsd  (%r15, %rax, 8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r14, %rax, 8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r14, %rax, 8)
    addq    $1, %rax
    cmpq    %rcx, %rax
    jl      .L_l_scalar_loop_2
.L_l_done_2:

    /* next j */
    addq    $8, %r13                # tmp row ptr += 8 (next column)
    addq    %r10, %r15              # C row ptr += C_stride (next row)
    addq    $1, %rbp
    cmpq    %rsi, %rbp              # j < nj
    jl      .L_j_loop_2

    /* next i */
    addq    %r8, %r13               # tmp row ptr += tmp_stride
    addq    %r10, %r14              # D row ptr += D_stride
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .L_i_loop_2

    /* ---------- epilogue ---------- */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
