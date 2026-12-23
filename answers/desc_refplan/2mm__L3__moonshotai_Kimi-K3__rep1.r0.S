/* mm2.S
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * Computes tmp = alpha * A * B, then D = beta * D + tmp * C.
 * All matrices row-major: element (i,j) of a matrix with c columns
 * is at index i*c + j.
 *
 * System V AMD64 argument mapping:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8 = tmp, r9 = A
 *   B, C, D passed on the stack.
 *
 * Register allocation after the prologue:
 *   r10 = B, r11 = C, r12 = D (loaded from stack)
 *   Phase 1: rbx = i, r13 -> tmp row i, r14 -> A row i,
 *            rbp = k, r15 -> B row k, rax = j, r9 = nj & -4
 *   Phase 2: rbx = i, r13 -> tmp row i, r14 -> D row i,
 *            rbp = j, r15 -> C row j, rax = l, r9 = nl & -4
 *   xmm0 = alpha (preserved), xmm1 = beta (preserved)
 *   ymm3 = beta broadcast, ymm2 = broadcast scalar, ymm4/ymm5 = temps
 */
    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* 6 pushes (48 bytes): stack args are now at 56/64/72(%rsp) */
    movq    56(%rsp), %r10          /* r10 = B */
    movq    64(%rsp), %r11          /* r11 = C */
    movq    72(%rsp), %r12          /* r12 = D */

    /* ------------------------------------------------------------------ */
    /* Phase 1: tmp = alpha * A * B                                       */
    /* ------------------------------------------------------------------ */
    movq    %r9, %r14               /* r14 -> row i of A (A is free now) */
    movq    %rsi, %r9
    andq    $-4, %r9                /* r9 = nj & -4 (vector bound) */

    xorl    %ebx, %ebx              /* i = 0 */
    movq    %r8, %r13               /* r13 -> row i of tmp */
.Lp1_i:
    cmpq    %rdi, %rbx
    jge     .Lphase2

    /* zero tmp[i][0..nj) (tmp contents are undefined on entry) */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax              /* j = 0 */
.Lp1_zero_vec:
    cmpq    %r9, %rax
    jge     .Lp1_zero_tail
    vmovups %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_zero_vec
.Lp1_zero_tail:
    cmpq    %rsi, %rax
    jge     .Lp1_zero_done
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_zero_tail
.Lp1_zero_done:

    xorl    %ebp, %ebp              /* k = 0 */
    movq    %r10, %r15              /* r15 -> row k of B */
.Lp1_k:
    cmpq    %rdx, %rbp
    jge     .Lp1_next_i

    /* s = alpha * A[i][k], broadcast into ymm2 */
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* tmp[i][j] += s * B[k][j] for j in [0,nj) */
    xorl    %eax, %eax              /* j = 0 */
.Lp1_vec:
    cmpq    %r9, %rax
    jge     .Lp1_tail
    vmovups (%r13,%rax,8), %ymm4
    vmovups (%r15,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovups %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_vec
.Lp1_tail:
    cmpq    %rsi, %rax
    jge     .Lp1_k_done
    vmovsd  (%r13,%rax,8), %xmm4
    vmovsd  (%r15,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_tail
.Lp1_k_done:
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15     /* next B row (stride 8*nj) */
    jmp     .Lp1_k
.Lp1_next_i:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     /* next tmp row (stride 8*nj) */
    leaq    (%r14,%rdx,8), %r14     /* next A row (stride 8*nk) */
    jmp     .Lp1_i

    /* ------------------------------------------------------------------ */
    /* Phase 2: D = beta * D + tmp * C                                    */
    /* ------------------------------------------------------------------ */
.Lphase2:
    movq    %rcx, %r9
    andq    $-4, %r9                /* r9 = nl & -4 (vector bound) */
    vbroadcastsd %xmm1, %ymm3       /* ymm3 = beta broadcast */

    xorl    %ebx, %ebx              /* i = 0 */
    movq    %r8, %r13               /* r13 -> row i of tmp */
    movq    %r12, %r14              /* r14 -> row i of D */
.Lp2_i:
    cmpq    %rdi, %rbx
    jge     .Ldone

    /* D[i][l] *= beta for l in [0,nl) */
    xorl    %eax, %eax              /* l = 0 */
.Lp2_scale_vec:
    cmpq    %r9, %rax
    jge     .Lp2_scale_tail
    vmovups (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovups %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_scale_vec
.Lp2_scale_tail:
    cmpq    %rcx, %rax
    jge     .Lp2_scale_done
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_scale_tail
.Lp2_scale_done:

    xorl    %ebp, %ebp              /* j = 0 */
    movq    %r11, %r15              /* r15 -> row j of C */
.Lp2_j:
    cmpq    %rsi, %rbp
    jge     .Lp2_next_i

    /* broadcast tmp[i][j] into ymm2 */
    vbroadcastsd (%r13,%rbp,8), %ymm2

    /* D[i][l] += tmp[i][j] * C[j][l] for l in [0,nl) */
    xorl    %eax, %eax              /* l = 0 */
.Lp2_vec:
    cmpq    %r9, %rax
    jge     .Lp2_tail
    vmovups (%r14,%rax,8), %ymm4
    vmovups (%r15,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovups %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_vec
.Lp2_tail:
    cmpq    %rcx, %rax
    jge     .Lp2_j_done
    vmovsd  (%r13,%rbp,8), %xmm2
    vmovsd  (%r15,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm2, %xmm5
    vmovsd  (%r14,%rax,8), %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_tail
.Lp2_j_done:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15     /* next C row (stride 8*nl) */
    jmp     .Lp2_j
.Lp2_next_i:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     /* next tmp row (stride 8*nj) */
    leaq    (%r14,%rcx,8), %r14     /* next D row (stride 8*nl) */
    jmp     .Lp2_i

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
