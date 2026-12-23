/*
 * mm2:  D = alpha * A * B * C + beta * D
 *
 *   void mm2(long ni, long nj, long nk, long nl,
 *            double alpha, double beta,
 *            double *tmp, const double *A, const double *B,
 *            const double *C, double *D)
 *
 * System V AMD64:
 *   rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
 *   r8=tmp, r9=A, [rsp+8]=B, [rsp+16]=C, [rsp+24]=D  (at entry)
 *
 * Strategy (all row-major, unit-stride inner loops, AVX 4x double):
 *   Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]   (i-k-j order)
 *   Phase 2: D[i][l]   = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]  (i-j-l)
 *
 * Note: nl (rcx) is saved in r15 across phase 1 (rcx is reused as
 * nj_vec); the C/D stack slots are reloaded when phase 2 starts.
 * rsp never moves after the six pushes, so the stack-arg offsets
 * 56/64/72 stay valid for the whole function.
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

    movq    56(%rsp), %r14          /* r14 = B                     */
    movq    %rcx, %r15              /* save nl in r15 for phase 1  */

    vbroadcastsd %xmm0, %ymm4       /* ymm4 = alpha x4 (xmm4=alpha)*/
    vbroadcastsd %xmm1, %ymm5       /* ymm5 = beta  x4 (xmm5=beta) */
    vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0 = 0                    */

/* ------------------------------------------------------------------
 * Phase 1: tmp = alpha * A * B
 *   rdi=ni rsi=nj rdx=nk rcx=nj_vec r8=tmp r9=A r14=B
 *   rbx=i r10=k r11=B row ptr r12=tmp row ptr r13=A row ptr rax=j
 * ------------------------------------------------------------------ */
    movq    %rsi, %rcx
    andq    $-4, %rcx               /* nj_vec = nj & -4            */
    movq    %r8, %r12               /* tmp row 0                   */
    movq    %r9, %r13               /* A row 0                     */
    xorl    %ebx, %ebx              /* i = 0                       */
.Lp1_i:
    cmpq    %rdi, %rbx
    jge     .Lp1_done

    /* zero tmp[i][*] */
    xorl    %eax, %eax
.Lp1_zv:
    cmpq    %rcx, %rax
    jge     .Lp1_zt
    vmovupd %ymm0, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_zv
.Lp1_zt:
    cmpq    %rsi, %rax
    jge     .Lp1_zd
    vmovsd  %xmm0, (%r12,%rax,8)
    incq    %rax
    jmp     .Lp1_zt
.Lp1_zd:

    /* for k: tmp[i][*] += A[i][k] * B[k][*] */
    xorl    %r10d, %r10d            /* k = 0                       */
    movq    %r14, %r11              /* B row 0                     */
.Lp1_k:
    cmpq    %rdx, %r10
    jge     .Lp1_kd
    vbroadcastsd (%r13,%r10,8), %ymm6   /* ymm6 = A[i][k]; xmm6 same */
    xorl    %eax, %eax
.Lp1_jv:
    cmpq    %rcx, %rax
    jge     .Lp1_jt
    vmovupd (%r11,%rax,8), %ymm7    /* B[k][j..j+3]                */
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  (%r12,%rax,8), %ymm7, %ymm7
    vmovupd %ymm7, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_jv
.Lp1_jt:
    cmpq    %rsi, %rax
    jge     .Lp1_jd
    vmovsd  (%r11,%rax,8), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  (%r12,%rax,8), %xmm7, %xmm7
    vmovsd  %xmm7, (%r12,%rax,8)
    incq    %rax
    jmp     .Lp1_jt
.Lp1_jd:
    incq    %r10
    leaq    (%r11,%rsi,8), %r11     /* next B row (stride nj)      */
    jmp     .Lp1_k
.Lp1_kd:

    /* tmp[i][*] *= alpha */
    xorl    %eax, %eax
.Lp1_av:
    cmpq    %rcx, %rax
    jge     .Lp1_at
    vmovupd (%r12,%rax,8), %ymm7
    vmulpd  %ymm4, %ymm7, %ymm7
    vmovupd %ymm7, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_av
.Lp1_at:
    cmpq    %rsi, %rax
    jge     .Lp1_ad
    vmovsd  (%r12,%rax,8), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    vmovsd  %xmm7, (%r12,%rax,8)
    incq    %rax
    jmp     .Lp1_at
.Lp1_ad:

    incq    %rbx
    leaq    (%r12,%rsi,8), %r12     /* next tmp row (stride nj)    */
    leaq    (%r13,%rdx,8), %r13     /* next A row   (stride nk)    */
    jmp     .Lp1_i
.Lp1_done:

/* ------------------------------------------------------------------
 * Phase 2: D = tmp * C + beta * D
 *   restore nl, load C and D from stack slots
 *   rdi=ni rsi=nj rcx=nl rdx=nl_vec r8=tmp r15=C rbp=D
 *   rbx=i r10=j r11=C row ptr r12=D row ptr r13=tmp row ptr rax=l
 * ------------------------------------------------------------------ */
    movq    %r15, %rcx              /* nl                          */
    movq    64(%rsp), %r15          /* r15 = C                     */
    movq    72(%rsp), %rbp          /* rbp = D                     */
    movq    %rcx, %rdx
    andq    $-4, %rdx               /* nl_vec = nl & -4 (nk dead)  */
    movq    %rbp, %r12              /* D row 0                     */
    movq    %r8, %r13               /* tmp row 0                   */
    xorl    %ebx, %ebx              /* i = 0                       */
.Lp2_i:
    cmpq    %rdi, %rbx
    jge     .Lp2_done

    /* D[i][*] *= beta */
    xorl    %eax, %eax
.Lp2_bv:
    cmpq    %rdx, %rax
    jge     .Lp2_bt
    vmovupd (%r12,%rax,8), %ymm7
    vmulpd  %ymm5, %ymm7, %ymm7
    vmovupd %ymm7, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_bv
.Lp2_bt:
    cmpq    %rcx, %rax
    jge     .Lp2_bd
    vmovsd  (%r12,%rax,8), %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vmovsd  %xmm7, (%r12,%rax,8)
    incq    %rax
    jmp     .Lp2_bt
.Lp2_bd:

    /* for j: D[i][*] += tmp[i][j] * C[j][*] */
    xorl    %r10d, %r10d            /* j = 0                       */
    movq    %r15, %r11              /* C row 0                     */
.Lp2_j:
    cmpq    %rsi, %r10
    jge     .Lp2_jd
    vbroadcastsd (%r13,%r10,8), %ymm6   /* ymm6 = tmp[i][j]          */
    xorl    %eax, %eax
.Lp2_lv:
    cmpq    %rdx, %rax
    jge     .Lp2_lt
    vmovupd (%r11,%rax,8), %ymm7    /* C[j][l..l+3]                */
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  (%r12,%rax,8), %ymm7, %ymm7
    vmovupd %ymm7, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_lv
.Lp2_lt:
    cmpq    %rcx, %rax
    jge     .Lp2_ld
    vmovsd  (%r11,%rax,8), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  (%r12,%rax,8), %xmm7, %xmm7
    vmovsd  %xmm7, (%r12,%rax,8)
    incq    %rax
    jmp     .Lp2_lt
.Lp2_ld:
    incq    %r10
    leaq    (%r11,%rcx,8), %r11     /* next C row (stride nl)      */
    jmp     .Lp2_j
.Lp2_jd:

    incq    %rbx
    leaq    (%r12,%rcx,8), %r12     /* next D row   (stride nl)    */
    leaq    (%r13,%rsi,8), %r13     /* next tmp row (stride nj)    */
    jmp     .Lp2_i
.Lp2_done:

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
