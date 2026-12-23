/* -----------------------------------------------------------------
   mm3.S
   void mm3(long ni, long nj, long nk, long nl, long nm,
            double *E, const double *A, const double *B,
            double *F, const double *C, const double *D,
            double *G);

   Computes  G = (A*B) * (C*D)  for row-major double matrices:
       A : ni x nk      B : nk x nj      E : ni x nj  (scratch/product)
       C : nj x nm      D : nm x nl      F : nj x nl  (scratch/product)
       G : ni x nl  (output)

   System V AMD64 ABI, GNU assembler, AT&T syntax.
   Uses AVX/AVX2 only (no AVX-512, no calls).
   ----------------------------------------------------------------- */

        .text

/* -----------------------------------------------------------------
   MATMUL O, L, R, I, K, J
       O = L * R          L : I x K,  R : K x J,  O : I x J
   All matrices row-major, all elements double precision.
   O is zeroed before accumulation, so its initial contents are
   ignored.  L and R are only read.
   Clobbers: rax rcx rdx rsi rdi r8 r9 r10 r11 ymm0-ymm3
   O, L, R, I, K, J must not live in any of those registers
   (register or %rsp-relative memory operands are fine).
   ----------------------------------------------------------------- */
        .macro  MATMUL  O, L, R, I, K, J

        movq    \O, %rdi                /* rdi = pointer to current out row */
        movq    \L, %rsi                /* rsi = pointer into left matrix   */
        movq    \J, %r11                /* r11 = N (# of columns of O and R) */
        movq    \I, %rax                /* rax = row counter                */
        vpxor   %ymm0, %ymm0, %ymm0     /* all-zero vector                  */

.Louter\@:
        testq   %rax, %rax
        jz      .Lodone\@

        /* ---- zero the current output row [rdi, rdi + N*8) -------- */
        movq    %rdi, %r8
        movq    %r11, %r9
.Lzvec\@:
        cmpq    $4, %r9
        jb      .Lzsc\@
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        subq    $4, %r9
        jmp     .Lzvec\@
.Lzsc\@:
.Lzsloop\@:
        testq   %r9, %r9
        jz      .Lzdone\@
        movq    $0, (%r8)
        addq    $8, %r8
        decq    %r9
        jmp     .Lzsloop\@
.Lzdone\@:

        /* ---- k loop: out_row += L[i][k] * R[k][*] ---------------- */
        movq    \R, %r10                /* base of right matrix           */
        movq    \K, %rcx                /* k counter                      */
.Lkloop\@:
        testq   %rcx, %rcx
        jz      .Lkdone\@

        vbroadcastsd (%rsi), %ymm3      /* broadcast scalar L[i][k]       */

        /* ---- axpy over one row of R (length N) ------------------ */
        movq    %rdi, %r8               /* destination row                */
        movq    %r10, %r9               /* source row R[k][*]             */
        movq    %r11, %rdx              /* element counter                */
.Lavec\@:
        cmpq    $4, %rdx
        jb      .Lasc\@
        vmovupd (%r8), %ymm1            /* dst */
        vmovupd (%r9), %ymm2            /* src */
        vmulpd  %ymm3, %ymm2, %ymm2     /* src * scalar */
        vaddpd  %ymm1, %ymm2, %ymm1     /* + dst        */
        vmovupd %ymm1, (%r8)
        addq    $32, %r8
        addq    $32, %r9
        subq    $4, %rdx
        jmp     .Lavec\@
.Lasc\@:
.Lascloop\@:
        testq   %rdx, %rdx
        jz      .Lasd\@
        vmovsd  (%r8), %xmm1
        vmovsd  (%r9), %xmm2
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%r8)
        addq    $8, %r8
        addq    $8, %r9
        decq    %rdx
        jmp     .Lascloop\@
.Lasd\@:

        addq    $8, %rsi                /* next element of left row       */
        leaq    (%r10,%r11,8), %r10     /* next row of right matrix       */
        decq    %rcx
        jmp     .Lkloop\@

.Lkdone\@:
        leaq    (%rdi,%r11,8), %rdi     /* next output row                */
        decq    %rax
        jmp     .Louter\@

.Lodone\@:
        .endm


/* ----------------------------------------------------------------- */
        .globl  mm3
        .type   mm3, @function
mm3:

        /* callee-saved registers kept for the whole computation */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* sizes */
        movq    %rdi, %r12              /* ni */
        movq    %rsi, %r13              /* nj */
        movq    %rdx, %r14              /* nk */
        movq    %rcx, %r15              /* nl */
        movq    %r8,  %rbp              /* nm */

        /*
         * Stack arguments (they move by 6*8 = 48 bytes because of the
         * six pushes above):
         *     56(%rsp) = E      64(%rsp) = A      72(%rsp) = B
         *     80(%rsp) = F      88(%rsp) = C      96(%rsp) = D
         *    104(%rsp) = G
         */

        /* E = A * B    (ni x nk) * (nk x nj)  ->  ni x nj */
        MATMUL  56(%rsp), 64(%rsp), 72(%rsp), %r12, %r14, %r13

        /* F = C * D    (nj x nm) * (nm x nl)  ->  nj x nl */
        MATMUL  80(%rsp), 88(%rsp), 96(%rsp), %r13, %rbp, %r15

        /* G = E * F    (ni x nj) * (nj x nl)  ->  ni x nl */
        MATMUL  104(%rsp), 56(%rsp), 80(%rsp), %r12, %r13, %r15

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
