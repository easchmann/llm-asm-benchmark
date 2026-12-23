/*  mm2  --  D = beta * D + alpha * (A * B) * C
 *
 *  A : ni x nk,  B : nk x nj,  C : nj x nl,  D : ni x nl,
 *  tmp : ni x nj (scratch),  all row-major, no overlap,
 *  all sizes >= 1.  D is both input and output.
 *
 *  System V AMD64 ABI
 *      ni %rdi, nj %rsi, nk %rdx, nl %rcx,
 *      alpha %xmm0, beta %xmm1,
 *      tmp %r8, A %r9,
 *      B 8(%rsp), C 16(%rsp), D 24(%rsp)   (at entry)
 *
 *  Per row i of the output we
 *      1) build tmp[i]     = alpha * (A[i] x B)   (accumulate over k,
 *                                                   then scale by alpha)
 *      2) D[i] = beta * D[i] + tmp[i] x C         (scale D, then axpy over j)
 *  Inner loops are vectorised over j (phase 1) and over l (phase 2),
 *  4 doubles per ymm register, scalar tail for 1..3 elements.
 *  Plain mul + add is used (no FMA) to stay behaviourally close to a
 *  straightforward scalar implementation.
 */

    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                    /* keep 16-byte stack alignment */

    movq    %rdi, %r15                  /* r15 = ni                    */
    movq    %rsi, %r12                  /* r12 = nj                    */
    movq    %rdx, %r13                  /* r13 = nk                    */
    movq    %rcx, %r14                  /* r14 = nl                    */
    movq    %r8,  %rbx                  /* rbx = &tmp[i][0]            */
    movq    %r9,  %rbp                  /* rbp = &A[i][0]              */
    movq    80(%rsp), %r10              /* r10 = &D[i][0]              */
    vmovapd %xmm0, %xmm14               /* xmm14 = alpha               */
    vmovapd %xmm1, %xmm15               /* xmm15 = beta                */

    xorq    %r11, %r11                  /* r11 = i                     */

.Lrow:
    cmpq    %r15, %r11
    jge     .Lend

    /* ----------  tmp[i][*] = 0  ---------- */
    vxorpd  %ymm2, %ymm2, %ymm2
    movq    %rbx, %rdi
    movq    %r12, %rcx
    shrq    $2, %rcx
    jz      .Lz_tail
.Lz_vec:
    vmovupd %ymm2, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lz_vec
.Lz_tail:
    movq    %r12, %rcx
    andq    $3, %rcx
    jz      .Lz_done
.Lz_sca:
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lz_sca
.Lz_done:

    /* ----------  tmp[i] += A[i][k] * B[k] , k = 0 .. nk-1  ---------- */
    movq    64(%rsp), %r8               /* r8 = &B[0][0]               */
    movq    %r13, %rax                  /* rax = k counter             */
.Lk:
    vmovsd  (%rbp), %xmm3               /* a = A[i][k]                 */
    addq    $8, %rbp
    vbroadcastsd %xmm3, %ymm4           /* ymm4 = a                    */

    movq    %r8, %rdx                   /* B row                       */
    movq    %rbx, %rdi                  /* tmp row                     */
    movq    %r12, %rcx
    shrq    $2, %rcx
    jz      .Lk_tail
.Lk_vec:
    vmovupd (%rdx), %ymm5
    vmovupd (%rdi), %ymm6
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi)
    addq    $32, %rdx
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lk_vec
.Lk_tail:
    movq    %r12, %rcx
    andq    $3, %rcx
    jz      .Lk_next
.Lk_sca:
    vmovsd  (%rdx), %xmm5
    vmovsd  (%rdi), %xmm6
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdi)
    addq    $8, %rdx
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lk_sca
.Lk_next:
    leaq    (%r8, %r12, 8), %r8         /* next B row                  */
    decq    %rax
    jnz     .Lk

    /* ----------  tmp[i] *= alpha  ---------- */
    vbroadcastsd %xmm14, %ymm2
    movq    %rbx, %rdi
    movq    %r12, %rcx
    shrq    $2, %rcx
    jz      .La_tail
.La_vec:
    vmovupd (%rdi), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     .La_vec
.La_tail:
    movq    %r12, %rcx
    andq    $3, %rcx
    jz      .La_done
.La_sca:
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .La_sca
.La_done:

    /* ----------  D[i] *= beta  ---------- */
    vbroadcastsd %xmm15, %ymm2
    movq    %r10, %rdi
    movq    %r14, %rcx
    shrq    $2, %rcx
    jz      .Lb_tail
.Lb_vec:
    vmovupd (%rdi), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lb_vec
.Lb_tail:
    movq    %r14, %rcx
    andq    $3, %rcx
    jz      .Lb_done
.Lb_sca:
    vmovsd  (%rdi), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lb_sca
.Lb_done:

    /* ----------  D[i] += tmp[i][j] * C[j] , j = 0 .. nj-1  ---------- */
    movq    72(%rsp), %r9               /* r9 = &C[0][0]               */
    movq    %rbx, %rsi                  /* rsi = &tmp[i][0]            */
    movq    %r12, %rax                  /* rax = j counter             */
.Lj:
    vmovsd  (%rsi), %xmm3               /* t = tmp[i][j]               */
    addq    $8, %rsi
    vbroadcastsd %xmm3, %ymm4           /* ymm4 = t                    */

    movq    %r9, %rdx                   /* C row                       */
    movq    %r10, %rdi                  /* D row                       */
    movq    %r14, %rcx
    shrq    $2, %rcx
    jz      .Lj_tail
.Lj_vec:
    vmovupd (%rdx), %ymm5
    vmovupd (%rdi), %ymm6
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi)
    addq    $32, %rdx
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lj_vec
.Lj_tail:
    movq    %r14, %rcx
    andq    $3, %rcx
    jz      .Lj_next
.Lj_sca:
    vmovsd  (%rdx), %xmm5
    vmovsd  (%rdi), %xmm6
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdi)
    addq    $8, %rdx
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lj_sca
.Lj_next:
    leaq    (%r9, %r14, 8), %r9         /* next C row                  */
    decq    %rax
    jnz     .Lj

    /* ----------  advance to next row  ---------- */
    leaq    (%rbx, %r12, 8), %rbx       /* next tmp row                */
    leaq    (%r10, %r14, 8), %r10       /* next D row                  */
    incq    %r11
    jmp     .Lrow

.Lend:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
    .section        .note.GNU-stack,"",@progbits
