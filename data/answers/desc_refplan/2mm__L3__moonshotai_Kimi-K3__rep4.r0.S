/* mm2.S
 *
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * tmp = alpha * A * B;  D = beta * D + tmp * C   (all row-major)
 *
 * System V:  rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
 *            r8=tmp, r9=A, B/C/D on the stack.
 * After six callee-saved pushes they are at 56/64/72(%rsp).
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

        movq    56(%rsp), %r10          # B
        movq    64(%rsp), %r11          # C
        movq    72(%rsp), %r12          # D

        vbroadcastsd %xmm1, %ymm3       # ymm3 = {beta,beta,beta,beta}

/* ------------------------------------------------------------------
 * Phase 1: tmp = alpha * A * B
 *   rbx=i, r13=&tmp[i][0], r14=&A[i][0], rbp=k, r15=&B[k][0],
 *   rax=j, r9 = nj & -4
 * ------------------------------------------------------------------ */
        movq    %r9, %r14               # r14 = A row pointer
        movq    %rsi, %r9
        andq    $-4, %r9                # nj rounded down to a multiple of 4
        xorq    %rbx, %rbx              # i = 0
        movq    %r8, %r13               # r13 = &tmp[0][0]

.L1_i:
        cmpq    %rdi, %rbx
        jae     .L1_done

        /* zero tmp row i (tmp contents undefined) */
        vxorpd  %ymm4, %ymm4, %ymm4
        xorq    %rax, %rax              # j = 0
.L1_zvec:
        cmpq    %r9, %rax
        jae     .L1_ztail
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .L1_zvec
.L1_ztail:
        cmpq    %rsi, %rax
        jae     .L1_kstart
.L1_zscalar:
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .L1_zscalar

.L1_kstart:
        xorq    %rbp, %rbp              # k = 0
        movq    %r10, %r15              # r15 = &B[0][0]
.L1_k:
        cmpq    %rdx, %rbp
        jae     .L1_rowdone

        vmulsd  (%r14,%rbp,8), %xmm0, %xmm2   # s = alpha * A[i][k]
        vbroadcastsd %xmm2, %ymm2

        xorq    %rax, %rax              # j = 0
.L1_vec:
        cmpq    %r9, %rax
        jae     .L1_tail
        vmovupd (%r15,%rax,8), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vmovupd (%r13,%rax,8), %ymm5
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .L1_vec
.L1_tail:
        cmpq    %rsi, %rax
        jae     .L1_ktaildone
.L1_scalar:
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  (%r13,%rax,8), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r13,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .L1_scalar
.L1_ktaildone:
        incq    %rbp
        leaq    (%r15,%rsi,8), %r15     # next row of B (+nj)
        jmp     .L1_k

.L1_rowdone:
        incq    %rbx
        leaq    (%r13,%rsi,8), %r13     # next row of tmp (+nj)
        leaq    (%r14,%rdx,8), %r14     # next row of A (+nk)
        jmp     .L1_i
.L1_done:

/* ------------------------------------------------------------------
 * Phase 2: D = beta * D + tmp * C
 *   rbx=i, r13=&tmp[i][0], r14=&D[i][0], rbp=j, r15=&C[j][0],
 *   rax=l, r9 = nl & -4, ymm3 = beta broadcast
 * ------------------------------------------------------------------ */
        movq    %rcx, %r9
        andq    $-4, %r9                # nl rounded down to a multiple of 4
        xorq    %rbx, %rbx              # i = 0
        movq    %r8, %r13               # r13 = &tmp[0][0]
        movq    %r12, %r14              # r14 = &D[0][0]

.L2_i:
        cmpq    %rdi, %rbx
        jae     .L2_done

        /* D row i *= beta */
        xorq    %rax, %rax              # l = 0
.L2_svec:
        cmpq    %r9, %rax
        jae     .L2_stail
        vmovupd (%r14,%rax,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .L2_svec
.L2_stail:
        cmpq    %rcx, %rax
        jae     .L2_jstart
.L2_sscalar:
        vmovsd  (%r14,%rax,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .L2_sscalar

.L2_jstart:
        xorq    %rbp, %rbp              # j = 0
        movq    %r11, %r15              # r15 = &C[0][0]
.L2_j:
        cmpq    %rsi, %rbp
        jae     .L2_rowdone

        vbroadcastsd (%r13,%rbp,8), %ymm2   # tmp[i][j]

        xorq    %rax, %rax              # l = 0
.L2_vec:
        cmpq    %r9, %rax
        jae     .L2_tail
        vmovupd (%r15,%rax,8), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vmovupd (%r14,%rax,8), %ymm5
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .L2_vec
.L2_tail:
        cmpq    %rcx, %rax
        jae     .L2_jtaildone
.L2_scalar:
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  (%r14,%rax,8), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r14,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .L2_scalar
.L2_jtaildone:
        incq    %rbp
        leaq    (%r15,%rcx,8), %r15     # next row of C (+nl)
        jmp     .L2_j

.L2_rowdone:
        incq    %rbx
        leaq    (%r13,%rsi,8), %r13     # next row of tmp (+nj)
        leaq    (%r14,%rcx,8), %r14     # next row of D (+nl)
        jmp     .L2_i
.L2_done:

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
