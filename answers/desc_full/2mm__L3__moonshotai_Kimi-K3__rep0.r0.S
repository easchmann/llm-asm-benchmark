/* mm2: D = beta*D + alpha*(A*B)*C
 * A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (row-major)
 * System V x86-64:
 *   rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
 *   r8=tmp, r9=A, [stack]=B,C,D
 */
    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $48, %rsp

    /* stack args (after 6 pushes + 48 bytes of locals) */
    mov     104(%rsp), %r10         /* B  */
    mov     112(%rsp), %r11         /* C  */
    mov     120(%rsp), %rbx         /* D  */

    /* broadcast alpha -> ymm4, beta -> ymm5 */
    vmovsd  %xmm0, 16(%rsp)
    vbroadcastsd 16(%rsp), %ymm4
    vmovsd  %xmm1, 24(%rsp)
    vbroadcastsd 24(%rsp), %ymm5

    /* vector loop bounds: nj4 = nj & ~3, nl4 = nl & ~3 */
    mov     %rsi, %rax
    and     $-4, %rax
    mov     %rax, 0(%rsp)           /* nj4 */
    mov     %rcx, %rax
    and     $-4, %rax
    mov     %rax, 8(%rsp)           /* nl4 */

/* ---------------- Phase 1: tmp = alpha * (A * B) ---------------- */
    xor     %r12, %r12              /* i = 0 */
.Lp1_i:
    cmp     %rdi, %r12
    jge     .Lp1_done

    mov     %rsi, %rax
    imul    %r12, %rax
    lea     (%r8,%rax,8), %r15      /* r15 = &tmp[i][0] */
    mov     %rdx, %rax
    imul    %r12, %rax
    lea     (%r9,%rax,8), %rbp      /* rbp = &A[i][0] */

    /* zero tmp row i */
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %r14, %r14              /* j = 0 */
.Lp1_zv:
    cmp     0(%rsp), %r14
    jge     .Lp1_ztail
    vmovupd %ymm0, (%r15,%r14,8)
    add     $4, %r14
    jmp     .Lp1_zv
.Lp1_ztail:
    cmp     %rsi, %r14
    jge     .Lp1_zdone
    vmovsd  %xmm0, (%r15,%r14,8)
    add     $1, %r14
    jmp     .Lp1_ztail
.Lp1_zdone:

    xor     %r13, %r13              /* k = 0 */
.Lp1_k:
    cmp     %rdx, %r13
    jge     .Lp1_kdone

    /* ymm1 = broadcast(alpha * A[i][k]) */
    vbroadcastsd (%rbp,%r13,8), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1

    mov     %rsi, %rax
    imul    %r13, %rax
    lea     (%r10,%rax,8), %rax     /* rax = &B[k][0] */

    xor     %r14, %r14              /* j = 0 */
.Lp1_jv:
    cmp     0(%rsp), %r14
    jge     .Lp1_jtail
    vmovupd (%rax,%r14,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r15,%r14,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%r14,8)
    add     $4, %r14
    jmp     .Lp1_jv
.Lp1_jtail:
    cmp     %rsi, %r14
    jge     .Lp1_jdone
    vmovsd  (%rax,%r14,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r15,%r14,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r15,%r14,8)
    add     $1, %r14
    jmp     .Lp1_jtail
.Lp1_jdone:
    add     $1, %r13
    jmp     .Lp1_k
.Lp1_kdone:
    add     $1, %r12
    jmp     .Lp1_i
.Lp1_done:

/* ---------------- Phase 2: D = beta*D + tmp * C ---------------- */
    xor     %r12, %r12              /* i = 0 */
.Lp2_i:
    cmp     %rdi, %r12
    jge     .Lp2_done

    mov     %rcx, %rax
    imul    %r12, %rax
    lea     (%rbx,%rax,8), %r15     /* r15 = &D[i][0] */
    mov     %rsi, %rax
    imul    %r12, %rax
    lea     (%r8,%rax,8), %rbp      /* rbp = &tmp[i][0] */

    /* D[i][:] *= beta */
    xor     %r14, %r14              /* l = 0 */
.Lp2_sv:
    cmp     8(%rsp), %r14
    jge     .Lp2_stail
    vmovupd (%r15,%r14,8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r15,%r14,8)
    add     $4, %r14
    jmp     .Lp2_sv
.Lp2_stail:
    cmp     %rcx, %r14
    jge     .Lp2_sdone
    vmovsd  (%r15,%r14,8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%r14,8)
    add     $1, %r14
    jmp     .Lp2_stail
.Lp2_sdone:

    xor     %r13, %r13              /* j = 0 */
.Lp2_j:
    cmp     %rsi, %r13
    jge     .Lp2_jdone

    /* ymm1 = broadcast(tmp[i][j]) */
    vbroadcastsd (%rbp,%r13,8), %ymm1

    mov     %rcx, %rax
    imul    %r13, %rax
    lea     (%r11,%rax,8), %rax     /* rax = &C[j][0] */

    xor     %r14, %r14              /* l = 0 */
.Lp2_lv:
    cmp     8(%rsp), %r14
    jge     .Lp2_ltail
    vmovupd (%rax,%r14,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r15,%r14,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%r14,8)
    add     $4, %r14
    jmp     .Lp2_lv
.Lp2_ltail:
    cmp     %rcx, %r14
    jge     .Lp2_ldone
    vmovsd  (%rax,%r14,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r15,%r14,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r15,%r14,8)
    add     $1, %r14
    jmp     .Lp2_ltail
.Lp2_ldone:
    add     $1, %r13
    jmp     .Lp2_j
.Lp2_jdone:
    add     $1, %r12
    jmp     .Lp2_i
.Lp2_done:

    vzeroupper
    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
