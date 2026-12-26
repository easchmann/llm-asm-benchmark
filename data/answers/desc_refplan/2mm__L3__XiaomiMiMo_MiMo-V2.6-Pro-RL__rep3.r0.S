/* mm2:  D = beta*D + alpha*(A*B)*C
 *
 *   A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj
 *   all row-major;  element (i,j) of a matrix with c columns is at i*c + j
 *
 * System V AMD64 arguments:
 *   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=tmp  r9=A
 *   xmm0=alpha  xmm1=beta
 *   8(%rsp)=B  16(%rsp)=C  24(%rsp)=D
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

        /* 6 pushes -> 48 bytes: B at 56(%rsp), C at 64(%rsp), D at 72(%rsp) */
        movq    56(%rsp), %r10          /* r10 = B (base, kept for the whole run) */
        movq    64(%rsp), %r11          /* r11 = C                              */
        movq    72(%rsp), %r12          /* r12 = D (row pointer in phase 2)     */

        /* ------------------------------------------------------------------
           Phase 1:  tmp = alpha * (A * B)
             rbx = i, r13 = row i of tmp, r14 = row i of A,
             rbp = k, r15 = row k of B, rax = j, r9 = nj & -4
           ------------------------------------------------------------------ */
        movq    %r9, %r14               /* r14 = &A[0][0]   (r9 is free now)   */
        movq    %r8, %r13               /* r13 = &tmp[0][0]                    */
        movq    %rsi, %r9
        andq    $-4, %r9                /* r9 = nj & -4 (length of vector part)*/

        xorq    %rbx, %rbx              /* i = 0 */
.L_rowA:
        /* tmp row i = 0 (tmp is scratch, contents undefined) */
        xorl    %eax, %eax
        testq   %r9, %r9
        jz      .L_zero_tail
        vxorpd  %ymm5, %ymm5, %ymm5
.L_zero_vec:
        vmovupd %ymm5, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .L_zero_vec
.L_zero_tail:
        cmpq    %rsi, %rax
        jae     .L_zero_done
.L_zero_tail_loop:
        movq    $0, (%r13,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .L_zero_tail_loop
.L_zero_done:

        movq    %r10, %r15              /* r15 = &B[0][0] */
        xorq    %rbp, %rbp              /* k = 0 */
.L_k:
        cmpq    %rdx, %rbp
        jae     .L_k_done

        /* s = alpha * A[i][k], broadcast to ymm2 */
        vmovsd  (%r14,%rbp,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vbroadcastsd %xmm2, %ymm2

        xorl    %eax, %eax
        testq   %r9, %r9
        jz      .L_k_scalar
.L_k_vec:
        vmovupd (%r15,%rax,8), %ymm4    /* B[k][j..j+3]      */
        vmulpd  %ymm2, %ymm4, %ymm4
        vmovupd (%r13,%rax,8), %ymm5    /* tmp[i][j..j+3]    */
        vaddpd  %ymm5, %ymm4, %ymm5
        vmovupd %ymm5, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .L_k_vec
.L_k_scalar:
        cmpq    %rsi, %rax
        jae     .L_k_next
.L_k_scalar_loop:
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  (%r13,%rax,8), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm5
        vmovsd  %xmm5, (%r13,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .L_k_scalar_loop
.L_k_next:
        leaq    (%r15,%rsi,8), %r15     /* next row of B */
        incq    %rbp
        jmp     .L_k
.L_k_done:
        leaq    (%r13,%rsi,8), %r13     /* next row of tmp */
        leaq    (%r14,%rdx,8), %r14     /* next row of A   */
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      .L_rowA

        /* ------------------------------------------------------------------
           Phase 2:  D = beta * D + tmp * C
             rbx = i, r13 = row i of tmp, r12 = row i of D,
             rbp = j, r15 = row j of C, rax = l, r9 = nl & -4
           ------------------------------------------------------------------ */
        vbroadcastsd %xmm1, %ymm3       /* ymm3 = beta broadcast */
        movq    %rcx, %r9
        andq    $-4, %r9                /* r9 = nl & -4          */
        movq    %r8, %r13               /* r13 = &tmp[0][0]      */
        xorq    %rbx, %rbx              /* i = 0                 */
.L_rowD:
        movq    %r11, %r15              /* r15 = &C[0][0]        */

        /* D row i *= beta */
        xorl    %eax, %eax
        testq   %r9, %r9
        jz      .L_scale_tail
.L_scale_vec:
        vmovupd (%r12,%rax,8), %ymm5
        vmulpd  %ymm3, %ymm5, %ymm5
        vmovupd %ymm5, (%r12,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .L_scale_vec
.L_scale_tail:
        cmpq    %rcx, %rax
        jae     .L_scale_done
.L_scale_tail_loop:
        vmovsd  (%r12,%rax,8), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vmovsd  %xmm5, (%r12,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .L_scale_tail_loop
.L_scale_done:

        xorq    %rbp, %rbp              /* j = 0 */
.L_j:
        cmpq    %rsi, %rbp
        jae     .L_j_done

        vmovsd  (%r13,%rbp,8), %xmm2    /* tmp[i][j] */
        vbroadcastsd %xmm2, %ymm2

        xorl    %eax, %eax
        testq   %r9, %r9
        jz      .L_axpy_tail
.L_axpy_vec:
        vmovupd (%r15,%rax,8), %ymm4    /* C[j][l..l+3]   */
        vmulpd  %ymm2, %ymm4, %ymm4
        vmovupd (%r12,%rax,8), %ymm5    /* D[i][l..l+3]   */
        vaddpd  %ymm5, %ymm4, %ymm5
        vmovupd %ymm5, (%r12,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .L_axpy_vec
.L_axpy_tail:
        cmpq    %rcx, %rax
        jae     .L_j_next
.L_axpy_tail_loop:
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  (%r12,%rax,8), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm5
        vmovsd  %xmm5, (%r12,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .L_axpy_tail_loop
.L_j_next:
        leaq    (%r15,%rcx,8), %r15     /* next row of C */
        incq    %rbp
        jmp     .L_j
.L_j_done:
        leaq    (%r13,%rsi,8), %r13     /* next row of tmp */
        leaq    (%r12,%rcx,8), %r12     /* next row of D   */
        incq    %rbx
        cmpq    %rdi, %rbx
        jb      .L_rowD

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
