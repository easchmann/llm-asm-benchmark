/* 
 * x86-64 AVX2 implementation of the mm2 kernel.
 * Computes:
 *   tmp = alpha * A * B        (ni x nj) = alpha * (ni x nk) * (nk x nj)
 *   D   = beta * D + tmp * C   (ni x nl) = beta * D + (ni x nj) * (nj x nl)
 * All matrices row-major.
 */

#include <linux/unistd.h>

.globl mm2
.type mm2, @function
mm2:
    /* ---------- prologue: save callee-saved registers ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15            /* 6*8 = 48 bytes */

    /* ---------- fetch stack arguments (B, C, D) ---------- */
    movq    56(%rsp), %r10   /* B */
    movq    64(%rsp), %r11   /* C */
    movq    72(%rsp), %r12   /* D */

    /* ---------- register assignment (per plan) ---------- */
    /* rdi = ni, rsi = nj, rdx = nk, rcx = nl */
    /* r8  = tmp, r9  = A (base) */
    /* xmm0 = alpha, xmm1 = beta */

    /* Broadcast alpha and beta once for vector use */
    vbroadcastsd   %xmm0, %ymm2      /* ymm2 = alpha broadcast */
    vbroadcastsd   %xmm1, %ymm3      /* ymm3 = beta  broadcast */

    /* Precompute vector loop limits */
    movq    %rsi, %r9
    andq    $-4, %r9                /* r9 = nj & -4  (phase 1 vector limit) */

    /* =================================================================
     * Phase 1: tmp = alpha * A * B
     * =============================================================== */
    xorq    %rbx, %rbx              /* i = 0 */
    movq    %r8, %r13               /* r13 = current tmp row (starts at tmp) */
    movq    %r9, %r14               /* r14 = current A row (starts at A)  */

.loop_i_phase1:
    /* ---- zero tmp[i] row (nj elements) ---- */
    xorq    %rax, %rax              /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0     /* zero vector */

.zero_vec:
    cmpq    %r9, %rax
    jge     .zero_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .zero_vec

.zero_scalar:
    cmpq    %rsi, %rax
    jge     .zero_done
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .zero_scalar

.zero_done:
    /* ---- inner loop over k ---- */
    xorq    %rbp, %rbp              /* k = 0 */
    movq    %r10, %r15              /* r15 = current B row (starts at B) */

.loop_k:
    cmpq    %rdx, %rbp
    jge     .end_k_loop

    /* load A[i,k], multiply by alpha, broadcast to ymm4 */
    vbroadcastsd (%r14,%rbp,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4     /* ymm4 = alpha * A[i,k] (broadcast) */

    /* vector loop over j (step 4) */
    xorq    %rax, %rax              /* j = 0 */
.vec_k:
    cmpq    %r9, %rax
    jge     .scalar_k
    vmovupd (%r15,%rax,8), %ymm5    /* load B[k, j:j+4] */
    vmulpd  %ymm4, %ymm5, %ymm5     /* ymm5 = alpha*A[i,k] * B[k, j:j+4] */
    vaddpd  (%r13,%rax,8), %ymm5, %ymm0  /* ymm0 = tmp[i, j:j+4] + ymm5 */
    vmovupd %ymm0, (%r13,%rax,8)    /* store back */
    addq    $4, %rax
    jmp     .vec_k

.scalar_k:
    cmpq    %rsi, %rax
    jge     .end_scalar_k
    vmovsd  (%r15,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5     /* xmm4 low = alpha*A[i,k] */
    vaddsd  (%r13,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .scalar_k

.end_scalar_k:
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15     /* advance B row by nj*8 bytes */
    jmp     .loop_k

.end_k_loop:
    /* advance to next row of tmp and A */
    leaq    (%r13,%rsi,8), %r13     /* tmp row stride = nj*8 */
    leaq    (%r14,%rdx,8), %r14     /* A row stride = nk*8 */
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .loop_i_phase1

    /* =================================================================
     * Phase 2: D = beta * D + tmp * C
     * =============================================================== */
    movq    %r8, %r13               /* r13 = tmp base again */
    movq    %r12, %r14              /* r14 = current D row (starts at D) */
    movq    %rcx, %r9
    andq    $-4, %r9                /* r9 = nl & -4  (phase 2 vector limit) */

    xorq    %rbx, %rbx              /* i = 0 */

.loop_i_phase2:
    /* ---- scale D[i] row by beta ---- */
    xorq    %rax, %rax              /* l = 0 */
.vec_scale_D:
    cmpq    %r9, %rax
    jge     .scalar_scale_D
    vmovupd (%r14,%rax,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0     /* ymm0 = beta * D[i, l:l+4] */
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .vec_scale_D

.scalar_scale_D:
    cmpq    %rcx, %rax
    jge     .scale_done
    vmovsd  (%r14,%rax,8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)
    incq    %rax
    jmp     .scalar_scale_D

.scale_done:
    /* ---- inner loop over j ---- */
    xorq    %rbp, %rbp              /* j = 0 */
    movq    %r11, %r15              /* r15 = current C row (starts at C) */

.loop_j:
    cmpq    %rsi, %rbp
    jge     .end_j_loop

    /* broadcast tmp[i,j] to ymm4 */
    vbroadcastsd (%r13,%rbp,8), %ymm4

    /* vector loop over l (step 4) */
    xorq    %rax, %rax              /* l = 0 */
.vec_j:
    cmpq    %r9, %rax
    jge     .scalar_j
    vmovupd (%r15,%rax,8), %ymm5    /* C[j, l:l+4] */
    vmulpd  %ymm4, %ymm5, %ymm5     /* ymm5 = tmp[i,j] * C[j, l:l+4] */
    vaddpd  (%r14,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)    /* D[i, l:l+4] += ... */
    addq    $4, %rax
    jmp     .vec_j

.scalar_j:
    cmpq    %rcx, %rax
    jge     .end_scalar_j
    vmovsd  (%r15,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5     /* xmm4 low = tmp[i,j] */
    vaddsd  (%r14,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)
    incq    %rax
    jmp     .scalar_j

.end_scalar_j:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15     /* advance C row by nl*8 bytes */
    jmp     .loop_j

.end_j_loop:
    /* advance to next row of tmp and D */
    leaq    (%r13,%rsi,8), %r13     /* tmp row stride = nj*8 */
    leaq    (%r14,%rcx,8), %r14     /* D  row stride = nl*8 */
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .loop_i_phase2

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
