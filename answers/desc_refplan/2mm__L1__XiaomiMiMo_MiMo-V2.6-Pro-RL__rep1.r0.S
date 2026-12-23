/* mm2(long ni, long nj, long nk, long nl,
       double alpha, double beta,
       double *tmp, const double *A, const double *B,
       const double *C, double *D)

   Register map (System V ABI):
     rdi = ni   rsi = nj   rdx = nk   rcx = nl
     r8  = tmp  r9  = A    xmm0 = alpha  xmm1 = beta
     stack args: 8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
     after 6 pushes B/C/D are at 56/64/72(%rsp).

   r10 = B base, r11 = C base, r12 = D base, r13/r14/r15 running row pointers.
   rbx = rows left, rbp = k (phase 1) / j (phase 2), rax = column index,
   r9  = vector limit (n & ~3) after A is copied to r14.                     */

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

        movq    56(%rsp), %r10          /* B */
        movq    64(%rsp), %r11          /* C */
        movq    72(%rsp), %r12          /* D */

        /* ======== phase 1: tmp = alpha * A * B ======== */
        movq    %r9, %r14               /* r14 -> row i of A */
        movq    %rsi, %r9
        andq    $-4, %r9                /* r9 = nj & ~3 */
        movq    %rdi, %rbx              /* rows remaining */
        movq    %r8, %r13               /* r13 -> row i of tmp */

.Lrow1:
        /* clear row i of tmp (its contents are undefined) */
        xorq    %rax, %rax
        vpxor   %ymm4, %ymm4, %ymm4
        testq   %r9, %r9
        jz      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm4, (%r13, %rax, 8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jl      .Lzero_vec
.Lzero_tail:
        cmpq    %rsi, %rax
        jge     .Lzero_done
        movq    $0, (%r13, %rax, 8)
        incq    %rax
        jmp     .Lzero_tail
.Lzero_done:

        movq    %r10, %r15              /* r15 -> row k of B */
        xorq    %rbp, %rbp              /* k = 0 */
.Lk1:
        cmpq    %rdx, %rbp
        jge     .Lk1_done

        vmovsd  (%r14, %rbp, 8), %xmm2  /* A[i][k]      */
        vmulsd  %xmm0, %xmm2, %xmm2     /* s = alpha*.. */
        vbroadcastsd %xmm2, %ymm2

        xorq    %rax, %rax
        testq   %r9, %r9
        jz      .Lj1_tail
.Lj1_vec:
        vmovupd (%r15, %rax, 8), %ymm4  /* B[k][j..]    */
        vmulpd  %ymm2, %ymm4, %ymm4     /* s * B        */
        vmovupd (%r13, %rax, 8), %ymm5  /* tmp[i][j..]  */
        vaddpd  %ymm4, %ymm5, %ymm5     /* +=           */
        vmovupd %ymm5, (%r13, %rax, 8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jl      .Lj1_vec
.Lj1_tail:
        cmpq    %rsi, %rax
        jge     .Lk1_next
        vmovsd  (%r15, %rax, 8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  (%r13, %rax, 8), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r13, %rax, 8)
        incq    %rax
        jmp     .Lj1_tail
.Lk1_next:
        leaq    (%r15, %rsi, 8), %r15   /* next row of B */
        incq    %rbp
        jmp     .Lk1
.Lk1_done:

        leaq    (%r13, %rsi, 8), %r13   /* next row of tmp */
        leaq    (%r14, %rdx, 8), %r14   /* next row of A   */
        decq    %rbx
        jg      .Lrow1

        /* ======== phase 2: D = beta * D + tmp * C ======== */
        movq    %rcx, %r9
        andq    $-4, %r9                /* r9 = nl & ~3 */
        movq    %r8, %r13               /* r13 -> row i of tmp */
        movq    %r12, %r14              /* r14 -> row i of D   */
        vbroadcastsd %xmm1, %ymm3       /* beta broadcast      */
        movq    %rdi, %rbx              /* rows remaining      */

.Lrow2:
        /* scale row i of D by beta */
        xorq    %rax, %rax
        testq   %r9, %r9
        jz      .Lscale_tail
.Lscale_vec:
        vmovupd (%r14, %rax, 8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r14, %rax, 8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jl      .Lscale_vec
.Lscale_tail:
        cmpq    %rcx, %rax
        jge     .Lscale_done
        vmovsd  (%r14, %rax, 8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14, %rax, 8)
        incq    %rax
        jmp     .Lscale_tail
.Lscale_done:

        movq    %r11, %r15              /* r15 -> row j of C */
        xorq    %rbp, %rbp              /* j = 0 */
.Lj2:
        cmpq    %rsi, %rbp
        jge     .Lj2_done

        vmovsd  (%r13, %rbp, 8), %xmm2  /* tmp[i][j] */
        vbroadcastsd %xmm2, %ymm2

        xorq    %rax, %rax
        testq   %r9, %r9
        jz      .Ll2_tail
.Ll2_vec:
        vmovupd (%r15, %rax, 8), %ymm4  /* C[j][l..]  */
        vmulpd  %ymm2, %ymm4, %ymm4     /* t * C      */
        vmovupd (%r14, %rax, 8), %ymm5  /* D[i][l..]  */
        vaddpd  %ymm4, %ymm5, %ymm5     /* +=         */
        vmovupd %ymm5, (%r14, %rax, 8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jl      .Ll2_vec
.Ll2_tail:
        cmpq    %rcx, %rax
        jge     .Lj2_next
        vmovsd  (%r15, %rax, 8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  (%r14, %rax, 8), %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r14, %rax, 8)
        incq    %rax
        jmp     .Ll2_tail
.Lj2_next:
        leaq    (%r15, %rcx, 8), %r15   /* next row of C   */
        incq    %rbp
        jmp     .Lj2
.Lj2_done:

        leaq    (%r13, %rsi, 8), %r13   /* next row of tmp */
        leaq    (%r14, %rcx, 8), %r14   /* next row of D   */
        decq    %rbx
        jg      .Lrow2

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
