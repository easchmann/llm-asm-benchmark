/*
 * mm2.S — double-precision two-stage matrix product (AVX/AVX2)
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]            (k over nk)
 * D[i][j]   = beta  * D[i][j] + sum_k tmp[i][k]*C[k][j] (k over nj)
 *
 * SysV: ni->rdi, nj->rsi, nk->rdx, nl->rcx, alpha->xmm0, beta->xmm1,
 *       tmp->r8, A->r9.  B, C, D arrive on the stack as arguments 7,8,9.
 *
 * Register plan:
 *   r10 = ni          rax = nj          rbx = nk          r12 = nl
 *   ymm0 = alpha      ymm1 = beta
 *   rdx = 8*nj  (tmp and B row stride, kept through both phases)
 *
 * Phase 1:  r9 = current A row, r8 = current tmp row, r13 = B base,
 *           rbp = i, rsi = j, rdi = k, rcx = B row walker.
 * Phase 2:  r8 = current tmp row, r15 = current D row, r14 = C base,
 *           r13 = 8*nl (C/D row stride), rbp = i, rsi = j, rdi = k,
 *           rcx = C row walker.
 *
 * Callee-saved registers rbp, rbx, r12-r15 are saved on entry and
 * restored in exact reverse order on the single exit path.
 */

    .text
    .globl  mm2
    .p2align 4
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                /* keep rsp 16-byte aligned */

    /* Stack arguments: entry rsp = rsp0; after 6 pushes and sub $8,
       rsp = rsp0-56, so B/C/D (originally at rsp0+8/16/24) are now
       at rsp+64/72/80. */
    movq    64(%rsp), %r13          /* B */
    movq    72(%rsp), %r14          /* C */
    movq    80(%rsp), %r15          /* D */

    movq    %rdi, %r10              /* ni */
    movq    %rsi, %rax              /* nj */
    movq    %rdx, %rbx              /* nk */
    movq    %rcx, %r12              /* nl */
    movq    %r8, (%rsp)             /* save tmp base for phase 2 */

    vbroadcastsd %xmm0, %ymm0       /* ymm0 = alpha */
    vbroadcastsd %xmm1, %ymm1       /* ymm1 = beta  */

    movq    %rax, %rdx
    shlq    $3, %rdx                /* rdx = nj*8 */

    /* ---------------- Phase 1: tmp = alpha * A * B ---------------- */
    xorl    %ebp, %ebp
.L1_i:
    cmpq    %r10, %rbp
    jge     .L1_idone
    xorl    %esi, %esi

.L1_v:                              /* vector columns, 4 at a time */
    leaq    4(%rsi), %rdi
    cmpq    %rax, %rdi
    jg      .L1_scalar              /* fewer than 4 columns left */
    leaq    (%r13,%rsi,8), %rcx     /* &B[0][j] */
    vxorpd  %xmm3, %xmm3, %xmm3     /* zero accumulator */
    xorl    %edi, %edi
.L1_vk:
    cmpq    %rbx, %rdi              /* k < nk ? */
    jge     .L1_vkdone
    vbroadcastsd (%r9,%rdi,8), %ymm2   /* A[i][k] */
    vmovupd (%rcx), %ymm4           /* B[k][j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    %rdx, %rcx              /* next B row */
    incq    %rdi
    jmp     .L1_vk
.L1_vkdone:
    vmulpd  %ymm0, %ymm3, %ymm3     /* * alpha */
    vmovupd %ymm3, (%r8,%rsi,8)     /* tmp[i][j..j+3] */
    addq    $4, %rsi
    jmp     .L1_v

.L1_scalar:                         /* scalar columns */
    cmpq    %rax, %rsi
    jge     .L1_jdone
    vxorpd  %xmm3, %xmm3, %xmm3
    leaq    (%r13,%rsi,8), %rcx     /* &B[0][j] */
    xorl    %edi, %edi
.L1_ks:
    cmpq    %rbx, %rdi
    jge     .L1_ksdone
    movsd   (%r9,%rdi,8), %xmm4     /* A[i][k] */
    mulsd   (%rcx), %xmm4           /* * B[k][j] */
    addsd   %xmm4, %xmm3
    addq    %rdx, %rcx
    incq    %rdi
    jmp     .L1_ks
.L1_ksdone:
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, (%r8,%rsi,8)
    incq    %rsi
    jmp     .L1_scalar

.L1_jdone:
    movq    %rbx, %rcx              /* advance to next A row */
    shlq    $3, %rcx
    addq    %rcx, %r9
    addq    %rdx, %r8               /* next tmp row */
    incq    %rbp
    jmp     .L1_i
.L1_idone:

    /* ---------------- Phase 2: D = beta*D + tmp*C ---------------- */
    movq    (%rsp), %r8             /* restart tmp at row 0 */
    movq    %r12, %r13
    shlq    $3, %r13                /* r13 = nl*8 : C/D row stride */

    xorl    %ebp, %ebp
.L2_i:
    cmpq    %r10, %rbp
    jge     .L2_done
    xorl    %esi, %esi

.L2_v:                              /* vector columns, 4 at a time */
    leaq    4(%rsi), %rdi
    cmpq    %r12, %rdi
    jg      .L2_scalar              /* fewer than 4 columns left */
    leaq    (%r14,%rsi,8), %rcx     /* &C[0][j] */
    vxorpd  %xmm3, %xmm3, %xmm3
    xorl    %edi, %edi
.L2_vk:
    cmpq    %rax, %rdi              /* k < nj ? */
    jge     .L2_vkdone
    vbroadcastsd (%r8,%rdi,8), %ymm2   /* tmp[i][k] */
    vmovupd (%rcx), %ymm4           /* C[k][j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    %r13, %rcx              /* next C row */
    incq    %rdi
    jmp     .L2_vk
.L2_vkdone:
    vmovupd (%r15,%rsi,8), %ymm2    /* D[i][j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2     /* * beta */
    vaddpd  %ymm2, %ymm3, %ymm3     /* + sum */
    vmovupd %ymm3, (%r15,%rsi,8)
    addq    $4, %rsi
    jmp     .L2_v

.L2_scalar:
    cmpq    %r12, %rsi
    jge     .L2_jdone
    vxorpd  %xmm3, %xmm3, %xmm3
    leaq    (%r14,%rsi,8), %rcx     /* &C[0][j] */
    xorl    %edi, %edi
.L2_ks:
    cmpq    %rax, %rdi
    jge     .L2_ksdone
    movsd   (%r8,%rdi,8), %xmm4     /* tmp[i][k] */
    mulsd   (%rcx), %xmm4           /* * C[k][j] */
    addsd   %xmm4, %xmm3
    addq    %r13, %rcx
    incq    %rdi
    jmp     .L2_ks
.L2_ksdone:
    movsd   (%r15,%rsi,8), %xmm4    /* D[i][j] */
    mulsd   %xmm1, %xmm4            /* * beta */
    addsd   %xmm3, %xmm4            /* + sum */
    movsd   %xmm4, (%r15,%rsi,8)
    incq    %rsi
    jmp     .L2_scalar

.L2_jdone:
    addq    %rdx, %r8               /* next tmp row */
    addq    %r13, %r15              /* next D row */
    incq    %rbp
    jmp     .L2_i

.L2_done:
    vzeroupper
    addq    $8, %rsp
    popq    %r15                    /* restore in exact reverse order */
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm2, .-mm2
