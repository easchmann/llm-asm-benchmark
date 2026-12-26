        .file   "mm3.S"
        .text

/* =====================================================================
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 *   G = (A*B) * (C*D),  with E = A*B and F = C*D used as scratch.
 *   All matrices are row-major;  sizes may be any values >= 1.
 *
 * Register / memory conventions used by MATMULK:
 *   %r12 = P  (rows of X rows of Z,  also input of Z)
 *   %r13 = Q  (cols of X rows of Y)
 *   %r14 = R  (cols of Y / Z)
 *   %r15 = X, %rbx = Y, %r8 = Z
 *   scratch: %rax %rcx %rdx %rsi %rdi %r9 %r10 %r11 ymm0..ymm11
 *   -104(%rbp) = i0 slot,  -96(%rbp) = j0 slot
 * ===================================================================== */

        /* -----------------------------------------------------------------
         *  MATMULK:  Z = X*Y   using a 4x8 register tile, k unrolled by two
         *  assumed up: r12,r13,r14,r15,rbx,r8 set
         * ----------------------------------------------------------------- */
        .macro  MATMULK
        movq    %r14, %r10
        shlq    $3, %r10                   /* r10 = R*8 byte row stride of Y,Z */
        movq    $0, -96(%rbp)              /* j0 = 0 */

.Ljloop\@:
        movq    -96(%rbp), %r11
        leaq    8(%r11), %rax
        cmpq    %r14, %rax
        ja      .Lcoltail\@                /* j0+8 > R -> tail columns */
        movq    $0, -104(%rbp)             /* i0 = 0 */

.Liloop\@:
        movq    -104(%rbp), %rcx
        leaq    4(%rcx), %rdx
        cmpq    %r12, %rdx
        ja      .Lrowtail\@                /* i0+4 > P -> tail rows */

        /* ---- x row pointer set ----------------------------------- */
        movq    %rcx, %rax
        imulq   %r13, %rax                 /* i0 * Q                       */
        leaq    (%r15,%rax,8), %rax        /* x0 = &X[i0][0]               */
        leaq    (%rax,%r13,8), %rcx        /* x1                           */
        leaq    (%rcx,%r13,8), %rdx        /* x2                           */
        leaq    (%rdx,%r13,8), %rsi        /* x3                           */
        movq    -96(%rbp), %rdi
        leaq    (%rbx,%rdi,8), %rdi        /* yp = &Y[0][j0]               */
        movq    %r13, %r9                  /* k = Q                        */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        /* possible extra k so that the rest of the loop is in pairs */
        testq   $1, %r9
        jz      .L48main\@

        vmovupd (%rdi), %ymm8
        vmovupd 32(%rdi), %ymm9
        vpbroadcastq (%rax), %ymm10
        vfmadd231pd %ymm10, %ymm8, %ymm0
        vfmadd231pd %ymm10, %ymm9, %ymm1
        vpbroadcastq (%rcx), %ymm11
        vfmadd231pd %ymm11, %ymm8, %ymm2
        vfmadd231pd %ymm11, %ymm9, %ymm3
        vpbroadcastq (%rdx), %ymm10
        vfmadd231pd %ymm10, %ymm8, %ymm4
        vfmadd231pd %ymm10, %ymm9, %ymm5
        vpbroadcastq (%rsi), %ymm11
        vfmadd231pd %ymm11, %ymm8, %ymm6
        vfmadd231pd %ymm11, %ymm9, %ymm7
        addq    $8, %rax
        addq    $8, %rcx
        addq    $8, %rdx
        addq    $8, %rsi
        addq    %r10, %rdi
        decq    %r9

.L48main\@:
        shrq    $1, %r9
        jz      .L48store\@
.L48k\@:
        /* --- k = t ---------------------------------------------- */
        vmovupd (%rdi), %ymm8
        vmovupd 32(%rdi), %ymm9
        vpbroadcastq (%rax), %ymm10
        vfmadd231pd %ymm10, %ymm8, %ymm0
        vfmadd231pd %ymm10, %ymm9, %ymm1
        vpbroadcastq (%rcx), %ymm11
        vfmadd231pd %ymm11, %ymm8, %ymm2
        vfmadd231pd %ymm11, %ymm9, %ymm3
        vpbroadcastq (%rdx), %ymm10
        vfmadd231pd %ymm10, %ymm8, %ymm4
        vfmadd231pd %ymm10, %ymm9, %ymm5
        vpbroadcastq (%rsi), %ymm11
        vfmadd231pd %ymm11, %ymm8, %ymm6
        vfmadd231pd %ymm11, %ymm9, %ymm7
        /* --- k = t+1 -------------------------------------------- */
        vmovupd (%rdi,%r10,1), %ymm8
        vmovupd 32(%rdi,%r10,1), %ymm9
        vpbroadcastq 8(%rax), %ymm10
        vfmadd231pd %ymm10, %ymm8, %ymm0
        vfmadd231pd %ymm10, %ymm9, %ymm1
        vpbroadcastq 8(%rcx), %ymm11
        vfmadd231pd %ymm11, %ymm8, %ymm2
        vfmadd231pd %ymm11, %ymm9, %ymm3
        vpbroadcastq 8(%rdx), %ymm10
        vfmadd231pd %ymm10, %ymm8, %ymm4
        vfmadd231pd %ymm10, %ymm9, %ymm5
        vpbroadcastq 8(%rsi), %ymm11
        vfmadd231pd %ymm11, %ymm8, %ymm6
        vfmadd231pd %ymm11, %ymm9, %ymm7

        addq    $16, %rax
        addq    $16, %rcx
        addq    $16, %rdx
        addq    $16, %rsi
        leaq    (%rdi,%r10,2), %rdi
        decq    %r9
        jnz     .L48k\@

.L48store\@:
        /* ---- store 4 rows x 8 cols ------------------------------ */
        movq    -104(%rbp), %rax
        imulq   %r14, %rax                 /* i0 * R                        */
        leaq    (%r8,%rax,8), %rax         /* &Z[i0][0]                     */
        movq    -96(%rbp), %rcx
        leaq    (%rax,%rcx,8), %rax        /* &Z[i0][j0]                    */
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        leaq    (%rax,%r10), %rcx
        vmovupd %ymm2, (%rcx)
        vmovupd %ymm3, 32(%rcx)
        leaq    (%rcx,%r10), %rdx
        vmovupd %ymm4, (%rdx)
        vmovupd %ymm5, 32(%rdx)
        leaq    (%rdx,%r10), %rsi
        vmovupd %ymm6, (%rsi)
        vmovupd %ymm7, 32(%rsi)

        addq    $4, -104(%rbp)             /* i0 += 4 */
        jmp     .Liloop\@

        /* ---- row tail (rows P&~3 .. P-1, current 8 col block) ---- */
.Lrowtail\@:
        movq    %r12, %rsi
        andq    $-4, %rsi                  /* i = P & ~3 */
.Lrtloop\@:
        cmpq    %r12, %rsi
        jge     .Ljnext\@

        movq    %rsi, %rax
        imulq   %r13, %rax
        leaq    (%r15,%rax,8), %rax        /* x = &X[i][0]                  */
        movq    -96(%rbp), %rdi
        leaq    (%rbx,%rdi,8), %rdi        /* yp = &Y[0][j0]                */
        movq    %r13, %r9
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
.Lrtk\@:
        vmovupd (%rdi), %ymm2
        vmovupd 32(%rdi), %ymm3
        vpbroadcastq (%rax), %ymm4
        vfmadd231pd %ymm4, %ymm2, %ymm0
        vfmadd231pd %ymm4, %ymm3, %ymm1
        addq    $8, %rax
        addq    %r10, %rdi
        decq    %r9
        jnz     .Lrtk\@

        movq    %rsi, %rax
        imulq   %r14, %rax
        leaq    (%r8,%rax,8), %rax         /* &Z[i][0]                      */
        movq    -96(%rbp), %rcx
        vmovupd %ymm0, (%rax,%rcx,8)
        vmovupd %ymm1, 32(%rax,%rcx,8)
        incq    %rsi
        jmp     .Lrtloop\@

.Ljnext\@:
        addq    $8, -96(%rbp)              /* j0 += 8 */
        jmp     .Ljloop\@

        /* ---- tail columns (R&~7 .. R-1) : scalar/FMA ------------- */
.Lcoltail\@:
        movq    %r14, %rax
        andq    $-8, %rax                  /* jt = R & ~7                   */
        cmpq    %r14, %rax
        jge     .Ldone\@
        xorl    %esi, %esi                 /* i = 0 */
.Lcti\@:
        cmpq    %r12, %rsi
        jge     .Ldone\@
        movq    %rsi, %rdi
        imulq   %r13, %rdi
        leaq    (%r15,%rdi,8), %rdi        /* xr = &X[i][0]                 */
        movq    %rsi, %rcx
        imulq   %r14, %rcx
        leaq    (%r8,%rcx,8), %rcx         /* zr = &Z[i][0]                 */
        movq    %r14, %r9
        andq    $-8, %r9                    /* j = jt                         */
.Lctj\@:
        cmpq    %r14, %r9
        jge     .Lctinext\@
        movq    %rdi, %rax                 /* xk = xr                       */
        movq    %r9, %rdx
        leaq    (%rbx,%rdx,8), %rdx        /* yk = &Y[0][j]                 */
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r13, %r11
.Lctk\@:
        vmovsd  (%rax), %xmm1
        vfmadd231sd (%rdx), %xmm1, %xmm0
        addq    $8, %rax
        addq    %r10, %rdx
        decq    %r11
        jnz     .Lctk\@
        vmovsd  %xmm0, (%rcx,%r9,8)
        incq    %r9
        jmp     .Lctj\@
.Lctinext\@:
        incq    %rsi
        jmp     .Lcti\@

.Ldone\@:
        .endm

        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $96, %rsp

        /* save register arguments
         * (stack arguments: A=16(%rbp) B=24(%rbp) F=32(%rbp)
         *                    C=40(%rbp) D=48(%rbp) G=56(%rbp))            */
        movq    %rdi, -48(%rbp)            /* ni */
        movq    %rsi, -56(%rbp)            /* nj */
        movq    %rdx, -64(%rbp)            /* nk */
        movq    %rcx, -72(%rbp)            /* nl */
        movq    %r8,  -80(%rbp)            /* nm */
        movq    %r9,  -88(%rbp)            /* E  */

        /* E = A * B  :  ni x nk  *  nk x nj  ->  ni x nj */
        movq    -48(%rbp), %r12            /* P = ni */
        movq    -64(%rbp), %r13            /* Q = nk */
        movq    -56(%rbp), %r14            /* R = nj */
        movq    16(%rbp), %r15             /* X = A */
        movq    24(%rbp), %rbx             /* Y = B */
        movq    -88(%rbp), %r8             /* Z = E */
        MATMULK

        /* F = C * D  :  nj x nm  *  nm x nl  ->  nj x nl */
        movq    -56(%rbp), %r12            /* P = nj */
        movq    -80(%rbp), %r13            /* Q = nm */
        movq    -72(%rbp), %r14            /* R = nl */
        movq    40(%rbp), %r15             /* X = C */
        movq    48(%rbp), %rbx             /* Y = D */
        movq    32(%rbp), %r8              /* Z = F */
        MATMULK

        /* G = E * F  :  ni x nj  *  nj x nl  ->  ni x nl */
        movq    -48(%rbp), %r12            /* P = ni */
        movq    -56(%rbp), %r13            /* Q = nj */
        movq    -72(%rbp), %r14            /* R = nl */
        movq    -88(%rbp), %r15            /* X = E */
        movq    32(%rbp), %rbx             /* Y = F */
        movq    56(%rbp), %r8              /* Z = G */
        MATMULK

        vzeroupper
        addq    $96, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
