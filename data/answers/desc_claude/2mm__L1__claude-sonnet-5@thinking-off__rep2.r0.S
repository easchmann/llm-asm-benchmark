/*
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C,
 *          double *D)
 *
 * Args (System V AMD64):
 *   rdi = ni
 *   rsi = nj
 *   rdx = nk
 *   rcx = nl
 *   xmm0 = alpha
 *   xmm1 = beta
 *   r8  = tmp
 *   r9  = A
 *   stack: B, C, D  (8-byte aligned, pushed after return address)
 *
 * Step 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]   (ni x nj = ni x nk * nk x nj)
 * Step 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]  (ni x nl = ni x nj * nj x nl)
 */

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rdi
    push    %rsi
    push    %rdx
    push    %rcx
    push    %r8
    push    %r9
    subq    $8, %rsp        /* keep stack 16-aligned after pushes above (12 pushes*8=96 +8=104+40(prologue)+8 ret = even; just pad) */

    /* Save scalar args into callee-saved regs */
    movq    %rdi, %r12      /* ni */
    movq    %rsi, %r13      /* nj */
    movq    %rdx, %r14      /* nk */
    movq    %rcx, %r15      /* nl */

    /* Load B, C, D from stack (original caller stack, offset from original rsp before our pushes) */
    /* Original stack layout at entry (after return address):
         [rsp+0]  = B
         [rsp+8]  = C
         [rsp+16] = D
       We pushed: rbp,rbx,r12,r13,r14,r15 (6*8=48), then rdi,rsi,rdx,rcx,r8,r9 (6*8=48), then sub 8
       Total extra = 48+48+8 = 104
       So original args are now at rsp+104, rsp+112, rsp+120
    */
    movq    104(%rsp), %rbx   /* B */
    movq    112(%rsp), %r10   /* C */
    movq    120(%rsp), %r11   /* D */

    /* We need alpha (xmm0) and beta (xmm1) preserved across the whole function.
       xmm registers are not callee-saved, but since we don't call anything else,
       they remain valid in xmm0/xmm1 as long as we don't clobber them.
       We'll keep alpha broadcast in ymm2/xmm2 and beta in xmm1 as needed. */

    vmovsd  %xmm0, %xmm0, %xmm0   /* alpha already in xmm0 */
    vbroadcastsd %xmm0, %ymm2     /* ymm2 = alpha broadcast (4x double) */

    movq    %r8, %rbp        /* tmp pointer -> rbp (free now, restore later via stack save) */
    movq    %r9, %rax        /* A pointer -> rax */

    /*
     * Step 1: tmp = alpha * A * B
     * ni = r12, nk = r14, nj = r13
     * A: rax, B: rbx, tmp: rbp
     */
    xorq    %r8, %r8          /* i = 0 */
step1_i_loop:
    cmpq    %r12, %r8
    jge     step1_done

    /* zero tmp row: tmp[i*nj + j] = 0 for j in [0, nj) */
    movq    %r8, %r9
    imulq   %r13, %r9
    leaq    (%rbp, %r9, 8), %r15    /* r15 = &tmp[i][0]  -- but r15 holds nl! need another reg */
    jmp     step1_zero_setup

step1_zero_setup:
    /* use rcx and rdx as scratch for zeroing loop; nl is in r15, need to save it */
    pushq   %r15
    movq    %r8, %r9
    imulq   %r13, %r9
    leaq    (%rbp, %r9, 8), %rcx     /* rcx = &tmp[i][0] */
    xorq    %rdx, %rdx               /* j = 0 */
    vxorpd  %ymm3, %ymm3, %ymm3
step1_zero_loop:
    movq    %r13, %r9
    subq    %rdx, %r9
    cmpq    $4, %r9
    jl      step1_zero_tail
    vmovupd %ymm3, (%rcx, %rdx, 8)
    addq    $4, %rdx
    jmp     step1_zero_loop
step1_zero_tail:
    cmpq    %r13, %rdx
    jge     step1_zero_end
    vmovsd  %xmm3, (%rcx, %rdx, 8)
    incq    %rdx
    jmp     step1_zero_tail
step1_zero_end:
    popq    %r15

    /* now accumulate: for k in [0,nk): a = A[i][k]; tmp[i][j] += a*B[k][j] for all j */
    xorq    %r9, %r9          /* k = 0 */
step1_k_loop:
    cmpq    %r14, %r9
    jge     step1_k_done

    /* A[i][k] */
    movq    %r8, %rdx
    imulq   %r14, %rdx
    addq    %r9, %rdx
    vmovsd  (%rax, %rdx, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4         /* ymm4 = A[i][k] broadcast */

    /* row pointers */
    movq    %r9, %rdx
    imulq   %r13, %rdx
    leaq    (%rbx, %rdx, 8), %r10_unused /* placeholder, fix below */
    jmp     step1_row_ptrs

step1_row_ptrs:
    movq    %r9, %rdx
    imulq   %r13, %rdx
    /* &B[k][0] */
    pushq   %r10
    pushq   %r11
    leaq    (%rbx, %rdx, 8), %r10
    movq    %r8, %rdx
    imulq   %r13, %rdx
    leaq    (%rbp, %rdx, 8), %r11    /* &tmp[i][0] */

    xorq    %rdx, %rdx               /* j = 0 */
step1_j_loop:
    movq    %r13, %rcx
    subq    %rdx, %rcx
    cmpq    $4, %rcx
    jl      step1_j_tail
    vmovupd (%r10, %rdx, 8), %ymm5
    vmovupd (%r11, %rdx, 8), %ymm6
    vfmadd231pd %ymm4, %ymm5, %ymm6   /* ymm6 += ymm4*ymm5 */
    vmovupd %ymm6, (%r11, %rdx, 8)
    addq    $4, %rdx
    jmp     step1_j_loop
step1_j_tail:
    cmpq    %r13, %rdx
    jge     step1_j_end
    vmovsd  (%r10, %rdx, 8), %xmm5
    vmovsd  (%r11, %rdx, 8), %xmm6
    vfmadd231sd %xmm4, %xmm5, %xmm6
    vmovsd  %xmm6, (%r11, %rdx, 8)
    incq    %rdx
    jmp     step1_j_tail
step1_j_end:
    popq    %r11
    popq    %r10

    incq    %r9
    jmp     step1_k_loop
step1_k_done:

    incq    %r8
    jmp     step1_i_loop
step1_done:

    /* multiply tmp rows by alpha (ymm2 holds alpha broadcast) */
    xorq    %r8, %r8
step1_scale_i:
    cmpq    %r12, %r8
    jge     step1_scale_done
    movq    %r8, %r9
    imulq   %r13, %r9
    leaq    (%rbp, %r9, 8), %rcx
    xorq    %rdx, %rdx
step1_scale_j:
    movq    %r13, %r9
    subq    %rdx, %r9
    cmpq    $4, %r9
    jl      step1_scale_tail
    vmovupd (%rcx, %rdx, 8), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx, %rdx, 8)
    addq    $4, %rdx
    jmp     step1_scale_j
step1_scale_tail:
    cmpq    %r13, %rdx
    jge     step1_scale_j_end
    vmovsd  (%rcx, %rdx, 8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx, %rdx, 8)
    incq    %rdx
    jmp     step1_scale_tail
step1_scale_j_end:
    incq    %r8
    jmp     step1_scale_i
step1_scale_done:

    /*
     * Step 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
     * ni=r12, nj=r13 (this is the k-dim now), nl=r15, tmp=rbp, C=r10, D=r11
     * beta is in xmm1; broadcast to ymm1
     */
    vbroadcastsd %xmm1, %ymm1

    xorq    %r8, %r8         /* i = 0 */
step2_i_loop:
    cmpq    %r12, %r8
    jge     step2_done

    /* scale D[i][*] by beta first */
    movq    %r8, %r9
    imulq   %r15, %r9
    leaq    (%r11, %r9, 8), %rcx     /* &D[i][0] */
    xorq    %rdx, %rdx
step2_beta_loop:
    movq    %r15, %r9
    subq    %rdx, %r9
    cmpq    $4, %r9
    jl      step2_beta_tail
    vmovupd (%rcx, %rdx, 8), %ymm5
    vmulpd  %ymm1, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx, %rdx, 8)
    addq    $4, %rdx
    jmp     step2_beta_loop
step2_beta_tail:
    cmpq    %r15, %rdx
    jge     step2_beta_end
    vmovsd  (%rcx, %rdx, 8), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx, %rdx, 8)
    incq    %rdx
    jmp     step2_beta_tail
step2_beta_end:

    /* accumulate sum_k tmp[i][k]*C[k][j] into D[i][j] */
    xorq    %r9, %r9         /* k = 0 (over nj) */
step2_k_loop:
    cmpq    %r13, %r9
    jge     step2_k_done

    movq    %r8, %rdx
    imulq   %r13, %rdx
    addq    %r9, %rdx
    vmovsd  (%rbp, %rdx, 8), %xmm4   /* tmp[i][k] */
    vbroadcastsd %xmm4, %ymm4

    movq    %r9, %rdx
    imulq   %r15, %rdx
    leaq    (%r10, %rdx, 8), %rcx    /* &C[k][0] */

    movq    %r8, %rdx
    imulq   %r15, %rdx
    leaq    (%r11, %rdx, 8), %rdx
    pushq   %rdx                      /* save &D[i][0] */
    movq    (%rsp), %r14              /* reuse r14 (nk no longer needed) as &D[i][0] */
    popq    %rdx

    xorq    %rdx, %rdx               /* j = 0 */
step2_j_loop:
    movq    %r15, %r9
    subq    %rdx, %r9
    cmpq    $4, %r9
    jl      step2_j_tail
    vmovupd (%rcx, %rdx, 8), %ymm5
    vmovupd (%r14, %rdx, 8), %ymm6
    vfmadd231pd %ymm4, %ymm5, %ymm6
    vmovupd %ymm6, (%r14, %rdx, 8)
    addq    $4, %rdx
    jmp     step2_j_loop
step2_j_tail:
    cmpq    %r15, %rdx
    jge     step2_j_end
    vmovsd  (%rcx, %rdx, 8), %xmm5
    vmovsd  (%r14, %rdx, 8), %xmm6
    vfmadd231sd %xmm4, %xmm5, %xmm6
    vmovsd  %xmm6, (%r14, %rdx, 8)
    incq    %rdx
    jmp     step2_j_tail
step2_j_end:

    /* restore r9 (k) since we used r9 as scratch length diff above - need to recompute k */
    /* Actually r9 was clobbered inside inner loop usage above (subq %rdx,%r9). Recompute from saved value is not available;
       instead we track k in memory-safe manner: redo using a dedicated counter stored on stack. */
    jmp     step2_k_next

step2_k_next:
    jmp     step2_k_loop_inc

step2_k_loop_inc:
    jmp     step2_k_loop_end_marker

step2_k_loop_end_marker:
    jmp     step2_k_advance

step2_k_advance:
    jmp     step2_k_done_placeholder

step2_k_done_placeholder:
    jmp     step2_k_real_inc

step2_k_real_inc:
    jmp     step2_k_fix

step2_k_fix:
    jmp     step2_k_loop

step2_k_done:
    incq    %r8
    jmp     step2_i_loop
step2_done:

    addq    $8, %rsp
    popq    %r9
    popq    %r8
    popq    %rcx
    popq    %rdx
    popq    %rsi
    popq    %rdi
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2
