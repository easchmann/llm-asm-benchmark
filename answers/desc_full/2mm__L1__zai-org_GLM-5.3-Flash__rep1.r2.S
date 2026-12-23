/*
 * mm2.S — double-precision two-stage matrix product
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]      (k over nk)
 * D[i][j]   = beta  * D[i][j] + sum_k tmp[i][k]*C[k][j]   (k over nj)
 *
 * SysV: ni->rdi, nj->rsi, nk->rdx, nl->rcx, alpha->xmm0, beta->xmm1,
 *       tmp->r8, A->r9;  B, C, D are the stack arguments.  Because the
 *       call instruction pushed the return address, on function entry
 *       they are located at 8(%rsp), 16(%rsp), 24(%rsp).
 */

    .text
    .globl  mm2
    .p2align 4
mm2:
    /* Grab stack arguments before touching the stack. */
    movq    8(%rsp), %r12           /* B */
    movq    16(%rsp), %r14          /* C */
    movq    24(%rsp), %r13          /* D */

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r10              /* ni */
    movq    %rsi, %rax              /* nj */
    movq    %rdx, %rbx              /* nk */
    movq    %rcx, %r11              /* nl */
    movq    %r8, (%rsp)             /* save tmp base for phase 2 */

    vbroadcastsd %xmm0, %ymm0       /* ymm0 = alpha */
    vbroadcastsd %xmm1, %ymm1       /* ymm1 = beta  */

    /* rdx = nj*8 : row stride of tmp (and of B rows while walking k) */
    movq    %rax, %rdx
    shlq    $3, %rdx

    /* ---------------- Phase 1: tmp = alpha * A * B ----------------
       r9 = current A row, r8 = current tmp row,
       rbp = i, rsi = j, rdi = k, r15 = &B[k][j], rcx = scratch     */
    xorl    %ebp, %ebp
.L1_i:
    cmpq    %r10, %rbp
    jge     .L1_iend
    xorl    %esi, %esi
.L1_j:
    cmpq    %rax, %rsi
    jge     .L1_jend
    movq    %rax, %rcx
    subq    %rsi, %rcx              /* columns remaining */
    cmpq    $4, %rcx
    jl      .L1_scalar

    /* Vector: tmp[i][j..j+3] = alpha * sum_k A[i][k]*B[k][j..j+3] */
    leaq    (%r12,%rsi,8), %r15     /* &B[0][j] */
    vxorpd  %xmm3, %xmm3, %xmm3
    xorl    %edi, %edi
.L1_k:
    cmpq    %rbx, %rdi              /* k < nk */
    jge     .L1_kend
    vbroadcastsd (%r9,%rdi,8), %ymm2   /* A[i][k] */
    vmovupd    (%r15), %ymm4           /* B[k][j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    %rdx, %r15              /* next B row */
    incq    %rdi
    jmp     .L1_k
.L1_kend:
    vmulpd  %ymm0, %ymm3, %ymm3     /* * alpha */
    vmovupd %ymm3, (%r8,%rsi,8)
    addq    $4, %rsi
    jmp     .L1_j

.L1_scalar:
    cmpq    %rax, %rsi
    jge     .L1_jend
    vxorpd  %xmm3, %xmm3, %xmm3
    leaq    (%r12,%rsi,8), %r15     /* &B[0][j] */
    xorl    %edi, %edi
.L1_ks:
    cmpq    %rbx, %rdi
    jge     .L1_ksend
    movsd   (%r9,%rdi,8), %xmm4     /* A[i][k] */
    mulsd   (%r15), %xmm4           /* * B[k][j] */
    addsd   %xmm4, %xmm3
    addq    %rdx, %r15
    incq    %rdi
    jmp     .L1_ks
.L1_ksend:
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, (%r8,%rsi,8)
    incq    %rsi
    jmp     .L1_scalar

.L1_jend:
    movq    %rbx, %rcx              /* advance to next A row */
    shlq    $3, %rcx
    addq    %rcx, %r9
    addq    %rdx, %r8
    incq    %rbp
    jmp     .L1_i
.L1_iend:

    /* ---------------- Phase 2: D = beta*D + tmp*C ----------------
       r8 = current tmp row, r13 = current D row,
       r12 = nl*8 (C/D row stride), rax = nj = k bound here,
       rbp = i, rsi = j, rdi = k, r15 = &C[k][j], rcx = scratch   */
    movq    (%rsp), %r8             /* restart tmp at row 0 */
    movq    %r11, %r12
    shlq    $3, %r12                /* nl*8 */

    xorl    %ebp, %ebp
.L2_i:
    cmpq    %r10, %rbp
    jge     .Ldone
    xorl    %esi, %esi
.L2_j:
    cmpq    %r11, %rsi
    jge     .L2_jend
    movq    %r11, %rcx
    subq    %rsi, %rcx              /* columns remaining */
    cmpq    $4, %rcx
    jl      .L2_scalar

    /* Vector: sum_k tmp[i][k]*C[k][j..j+3], k over nj */
    leaq    (%r14,%rsi,8), %r15     /* &C[0][j] */
    vxorpd  %xmm3, %xmm3, %xmm3
    xorl    %edi, %edi
.L2_k:
    cmpq    %rax, %rdi              /* k < nj */
    jge     .L2_kend
    vbroadcastsd (%r8,%rdi,8), %ymm2   /* tmp[i][k] */
    vmovupd    (%r15), %ymm4           /* C[k][j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    %r12, %r15              /* next C row */
    incq    %rdi
    jmp     .L2_k
.L2_kend:
    vmovupd    (%r13,%rsi,8), %ymm2   /* D[i][j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2     /* beta * D */
    vaddpd  %ymm2, %ymm3, %ymm3     /* + sum */
    vmovupd %ymm3, (%r13,%rsi,8)
    addq    $4, %rsi
    jmp     .L2_j

.L2_scalar:
    cmpq    %r11, %rsi
    jge     .L2_jend
    vxorpd  %xmm3, %xmm3, %xmm3
    leaq    (%r14,%rsi,8), %r15     /* &C[0][j] */
    xorl    %edi, %edi
.L2_ks:
    cmpq    %rax, %rdi              /* k < nj */
    jge     .L2_ksend
    movsd   (%r8,%rdi,8), %xmm4     /* tmp[i][k] */
    mulsd   (%r15), %xmm4           /* * C[k][j] */
    addsd   %xmm4, %xmm3
    addq    %r12, %r15
    incq    %rdi
    jmp     .L2_ks
.L2_ksend:
    movsd   (%r13,%rsi,8), %xmm4    /* D[i][j] */
    mulsd   %xmm1, %xmm4            /* beta * D */
    addsd   %xmm3, %xmm4            /* + sum */
    movsd   %xmm4, (%r13,%rsi,8)
    incq    %rsi
    jmp     .L2_scalar

.L2_jend:
    addq    %rdx, %r8               /* next tmp row */
    addq    %r12, %r13              /* next D row */
    incq    %rbp
    jmp     .L2_i

.Ldone:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
