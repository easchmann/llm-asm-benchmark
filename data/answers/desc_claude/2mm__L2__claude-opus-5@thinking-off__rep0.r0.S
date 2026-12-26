/* call-id: 711025 */
/* D = alpha*A*B*C + beta*D,  tmp = alpha*A*B  */

        .text
        .globl  mm2
        .type   mm2, @function

/* ---------------- register / stack map ----------------
   Incoming:
     rdi = ni
     rsi = nj
     rdx = nk
     rcx = nl
     xmm0 = alpha
     xmm1 = beta
     r8  = tmp
     r9  = A
     8(%rsp)  = B      (after prologue: adjusted)
     16(%rsp) = C
     24(%rsp) = D

   Locals (in our own frame, after saving callee-saved regs):
     -8(%rbp)  : ni
     -16(%rbp) : nj
     -24(%rbp) : nk
     -32(%rbp) : nl
     -40(%rbp) : tmp
     -48(%rbp) : A
     -56(%rbp) : B
     -64(%rbp) : C
     -72(%rbp) : D
     -80(%rbp) : alpha (double)
     -88(%rbp) : beta  (double)
   ------------------------------------------------------ */

mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $112, %rsp

        /* stack args: return addr at 8(%rbp), saved rbp at 0(%rbp)
           so caller's stack args begin at 16(%rbp) */
        movq    16(%rbp), %rax          /* B */
        movq    24(%rbp), %r10          /* C */
        movq    32(%rbp), %r11          /* D */

        movq    %rdi, -8(%rbp)          /* ni */
        movq    %rsi, -16(%rbp)         /* nj */
        movq    %rdx, -24(%rbp)         /* nk */
        movq    %rcx, -32(%rbp)         /* nl */
        movq    %r8,  -40(%rbp)         /* tmp */
        movq    %r9,  -48(%rbp)         /* A */
        movq    %rax, -56(%rbp)         /* B */
        movq    %r10, -64(%rbp)         /* C */
        movq    %r11, -72(%rbp)         /* D */
        movsd   %xmm0, -80(%rbp)        /* alpha */
        movsd   %xmm1, -88(%rbp)        /* beta  */

        /* ni, nj, nk, nl are all >= 1 per the contract, so no
           degenerate-size early exits are needed; every loop below
           is a do/while over at least one iteration.  Still, guard
           defensively with <=0 tests to be safe. */
        cmpq    $0, -8(%rbp)
        jle     .Ldone
        cmpq    $0, -16(%rbp)
        jle     .Lstage2_prep_only
        cmpq    $0, -32(%rbp)
        jle     .Ldone

/* ==========================================================
   STAGE 1:  tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
   Row-wise:  tmp_row = 0 ; for k: tmp_row += (alpha*A[i][k]) * B_row_k
   ========================================================== */

        vbroadcastsd -80(%rbp), %ymm15          /* alpha splat */

        xorq    %r12, %r12                      /* i = 0 */
        movq    -40(%rbp), %r13                 /* tmpRow = tmp     */
        movq    -48(%rbp), %r14                 /* ARow   = A       */

.Ls1_i:
        /* ---- zero tmp row (nj doubles) ---- */
        movq    -16(%rbp), %rcx                 /* nj */
        movq    %r13, %rdi
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rcx, %rax
        andq    $-16, %rax                      /* nj rounded down to 16 */
        jz      .Ls1_zero_tail8
        leaq    (%rdi,%rax,8), %rdx             /* end pointer */
.Ls1_zero16:
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm0, 32(%rdi)
        vmovupd %ymm0, 64(%rdi)
        vmovupd %ymm0, 96(%rdi)
        addq    $128, %rdi
        cmpq    %rdx, %rdi
        jb      .Ls1_zero16
.Ls1_zero_tail8:
        movq    %rcx, %rax
        andq    $-16, %rax
        movq    %rcx, %rbx
        subq    %rax, %rbx                      /* remaining count */
        cmpq    $8, %rbx
        jb      .Ls1_zero_tail4
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm0, 32(%rdi)
        addq    $64, %rdi
        subq    $8, %rbx
.Ls1_zero_tail4:
        cmpq    $4, %rbx
        jb      .Ls1_zero_tail1
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rbx
.Ls1_zero_tail1:
        testq   %rbx, %rbx
        jz      .Ls1_zero_done
.Ls1_zero1:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rbx
        jnz     .Ls1_zero1
.Ls1_zero_done:

        /* ---- for k = 0 .. nk-1 : tmp_row += (alpha*A[i][k]) * B[k][*] ---- */
        movq    -24(%rbp), %r15                 /* k counter = nk */
        cmpq    $0, %r15
        jle     .Ls1_next_i
        movq    -56(%rbp), %rbx                 /* BRow = B */
        xorq    %r11, %r11                      /* k index for A offset */

.Ls1_k:
        vmovsd  (%r14,%r11,8), %xmm1            /* A[i][k] */
        vmulsd  %xmm15, %xmm1, %xmm1            /* * alpha */
        /* skip entirely if zero? not worth a branch; just go */
        vbroadcastsd %xmm1, %ymm1

        movq    -16(%rbp), %rcx                 /* nj */
        movq    %r13, %rdi                      /* dst = tmp row */
        movq    %rbx, %rsi                      /* src = B row k */

        movq    %rcx, %rax
        andq    $-16, %rax
        jz      .Ls1_axpy_tail8
        leaq    (%rdi,%rax,8), %rdx
.Ls1_axpy16:
        vmovupd (%rsi),    %ymm2
        vmovupd 32(%rsi),  %ymm3
        vmovupd 64(%rsi),  %ymm4
        vmovupd 96(%rsi),  %ymm5
        vmovupd (%rdi),    %ymm6
        vmovupd 32(%rdi),  %ymm7
        vmovupd 64(%rdi),  %ymm8
        vmovupd 96(%rdi),  %ymm9
        vfmadd231pd %ymm1, %ymm2, %ymm6
        vfmadd231pd %ymm1, %ymm3, %ymm7
        vfmadd231pd %ymm1, %ymm4, %ymm8
        vfmadd231pd %ymm1, %ymm5, %ymm9
        vmovupd %ymm6, (%rdi)
        vmovupd %ymm7, 32(%rdi)
        vmovupd %ymm8, 64(%rdi)
        vmovupd %ymm9, 96(%rdi)
        addq    $128, %rsi
        addq    $128, %rdi
        cmpq    %rdx, %rdi
        jb      .Ls1_axpy16
.Ls1_axpy_tail8:
        movq    %rcx, %rax
        andq    $-16, %rax
        movq    %rcx, %r10
        subq    %rax, %r10
        cmpq    $8, %r10
        jb      .Ls1_axpy_tail4
        vmovupd (%rsi),   %ymm2
        vmovupd 32(%rsi), %ymm3
        vmovupd (%rdi),   %ymm6
        vmovupd 32(%rdi), %ymm7
        vfmadd231pd %ymm1, %ymm2, %ymm6
        vfmadd231pd %ymm1, %ymm3, %ymm7
        vmovupd %ymm6, (%rdi)
        vmovupd %ymm7, 32(%rdi)
        addq    $64, %rsi
        addq    $64, %rdi
        subq    $8, %r10
.Ls1_axpy_tail4:
        cmpq    $4, %r10
        jb      .Ls1_axpy_tail1
        vmovupd (%rsi), %ymm2
        vmovupd (%rdi), %ymm6
        vfmadd231pd %ymm1, %ymm2, %ymm6
        vmovupd %ymm6, (%rdi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %r10
.Ls1_axpy_tail1:
        testq   %r10, %r10
        jz      .Ls1_axpy_done
.Ls1_axpy1:
        vmovsd  (%rsi), %xmm2
        vmovsd  (%rdi), %xmm6
        vfmadd231sd %xmm1, %xmm2, %xmm6
        vmovsd  %xmm6, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %r10
        jnz     .Ls1_axpy1
.Ls1_axpy_done:

        /* advance B row pointer by nj doubles, k++ */
        movq    -16(%rbp), %rax
        leaq    (%rbx,%rax,8), %rbx
        incq    %r11
        decq    %r15
        jnz     .Ls1_k

.Ls1_next_i:
        /* tmpRow += nj, ARow += nk, i++ */
        movq    -16(%rbp), %rax
        leaq    (%r13,%rax,8), %r13
        movq    -24(%rbp), %rax
        leaq    (%r14,%rax,8), %r14
        incq    %r12
        cmpq    -8(%rbp), %r12
        jb      .Ls1_i

/* ==========================================================
   STAGE 2:  D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]
   Row-wise:  D_row *= beta ; for j: D_row += tmp[i][j]*C_row_j
   ========================================================== */
.Lstage2:
        cmpq    $0, -32(%rbp)
        jle     .Ldone
        cmpq    $0, -8(%rbp)
        jle     .Ldone

        vbroadcastsd -88(%rbp), %ymm15          /* beta splat */

        xorq    %r12, %r12                      /* i = 0 */
        movq    -72(%rbp), %r13                 /* DRow   = D   */
        movq    -40(%rbp), %r14                 /* tmpRow = tmp */

.Ls2_i:
        /* ---- D row *= beta ---- */
        movq    -32(%rbp), %rcx                 /* nl */
        movq    %r13, %rdi
        movq    %rcx, %rax
        andq    $-16, %rax
        jz      .Ls2_scale_tail8
        leaq    (%rdi,%rax,8), %rdx
.Ls2_scale16:
        vmovupd (%rdi),   %ymm0
        vmovupd 32(%rdi), %ymm1
        vmovupd 64(%rdi), %ymm2
        vmovupd 96(%rdi), %ymm3
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm1, 32(%rdi)
        vmovupd %ymm2, 64(%rdi)
        vmovupd %ymm3, 96(%rdi)
        addq    $128, %rdi
        cmpq    %rdx, %rdi
        jb      .Ls2_scale16
.Ls2_scale_tail8:
        movq    %rcx, %rax
        andq    $-16, %rax
        movq    %rcx, %rbx
        subq    %rax, %rbx
        cmpq    $8, %rbx
        jb      .Ls2_scale_tail4
        vmovupd (%rdi),   %ymm0
        vmovupd 32(%rdi), %ymm1
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm1, 32(%rdi)
        addq    $64, %rdi
        subq    $8, %rbx
.Ls2_scale_tail4:
        cmpq    $4, %rbx
        jb      .Ls2_scale_tail1
        vmovupd (%rdi), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rbx
.Ls2_scale_tail1:
        testq   %rbx, %rbx
        jz      .Ls2_scale_done
.Ls2_scale1:
        vmovsd  (%rdi), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rbx
        jnz     .Ls2_scale1
.Ls2_scale_done:

        /* ---- for j = 0 .. nj-1 : D_row += tmp[i][j] * C[j][*] ---- */
        movq    -16(%rbp), %r15                 /* j counter = nj */
        cmpq    $0, %r15
        jle     .Ls2_next_i
        movq    -64(%rbp), %rbx                 /* CRow = C */
        xorq    %r11, %r11                      /* j index */

.Ls2_j:
        vbroadcastsd (%r14,%r11,8), %ymm1       /* tmp[i][j] splat */

        movq    -32(%rbp), %rcx                 /* nl */
        movq    %r13, %rdi                      /* dst = D row   */
        movq    %rbx, %rsi                      /* src = C row j */

        movq    %rcx, %rax
        andq    $-16, %rax
        jz      .Ls2_axpy_tail8
        leaq    (%rdi,%rax,8), %rdx
.Ls2_axpy16:
        vmovupd (%rsi),    %ymm2
        vmovupd 32(%rsi),  %ymm3
        vmovupd 64(%rsi),  %ymm4
        vmovupd 96(%rsi),  %ymm5
        vmovupd (%rdi),    %ymm6
        vmovupd 32(%rdi),  %ymm7
        vmovupd 64(%rdi),  %ymm8
        vmovupd 96(%rdi),  %ymm9
        vfmadd231pd %ymm1, %ymm2, %ymm6
        vfmadd231pd %ymm1, %ymm3, %ymm7
        vfmadd231pd %ymm1, %ymm4, %ymm8
        vfmadd231pd %ymm1, %ymm5, %ymm9
        vmovupd %ymm6, (%rdi)
        vmovupd %ymm7, 32(%rdi)
        vmovupd %ymm8, 64(%rdi)
        vmovupd %ymm9, 96(%rdi)
        addq    $128, %rsi
        addq    $128, %rdi
        cmpq    %rdx, %rdi
        jb      .Ls2_axpy16
.Ls2_axpy_tail8:
        movq    %rcx, %rax
        andq    $-16, %rax
        movq    %rcx, %r10
        subq    %rax, %r10
        cmpq    $8, %r10
        jb      .Ls2_axpy_tail4
        vmovupd (%rsi),   %ymm2
        vmovupd 32(%rsi), %ymm3
        vmovupd (%rdi),   %ymm6
        vmovupd 32(%rdi), %ymm7
        vfmadd231pd %ymm1, %ymm2, %ymm6
        vfmadd231pd %ymm1, %ymm3, %ymm7
        vmovupd %ymm6, (%rdi)
        vmovupd %ymm7, 32(%rdi)
        addq    $64, %rsi
        addq    $64, %rdi
        subq    $8, %r10
.Ls2_axpy_tail4:
        cmpq    $4, %r10
        jb      .Ls2_axpy_tail1
        vmovupd (%rsi), %ymm2
        vmovupd (%rdi), %ymm6
        vfmadd231pd %ymm1, %ymm2, %ymm6
        vmovupd %ymm6, (%rdi)
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %r10
.Ls2_axpy_tail1:
        testq   %r10, %r10
        jz      .Ls2_axpy_done
.Ls2_axpy1:
        vmovsd  (%rsi), %xmm2
        vmovsd  (%rdi), %xmm6
        vfmadd231sd %xmm1, %xmm2, %xmm6
        vmovsd  %xmm6, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %r10
        jnz     .Ls2_axpy1
.Ls2_axpy_done:

        /* CRow += nl doubles, j++ */
        movq    -32(%rbp), %rax
        leaq    (%rbx,%rax,8), %rbx
        incq    %r11
        decq    %r15
        jnz     .Ls2_j

.Ls2_next_i:
        /* DRow += nl, tmpRow += nj, i++ */
        movq    -32(%rbp), %rax
        leaq    (%r13,%rax,8), %r13
        movq    -16(%rbp), %rax
        leaq    (%r14,%rax,8), %r14
        incq    %r12
        cmpq    -8(%rbp), %r12
        jb      .Ls2_i

        jmp     .Ldone

/* nj <= 0 : the product A*B*C contributes nothing, so D = beta*D only.
   (Defensive path; contract says nj >= 1.)                          */
.Lstage2_prep_only:
        jmp     .Lstage2

.Ldone:
        vzeroupper
        addq    $112, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section        .note.GNU-stack,"",@progbits
