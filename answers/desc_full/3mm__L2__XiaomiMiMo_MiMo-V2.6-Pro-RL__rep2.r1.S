/* =================================================================
   mm3.S
   void mm3(long ni, long nj, long nk, long nl, long nm,
            double *E, const double *A, const double *B,
            double *F, const double *C, const double *D,
            double *G);

   Computes   G = (A*B) * (C*D)
   Row-major double precision matrices:
       A : ni x nk,  B : nk x nj,  E : ni x nj   (scratch, result of A*B)
       C : nj x nm,  D : nm x nl,  F : nj x nl   (scratch, result of C*D)
       G : ni x nl   (output)

   System V AMD64 ABI, GNU assembler, AT&T syntax.
   Uses SSE2/AVX/AVX2 only (no AVX-512, no function calls).

   Argument registers at entry:
       %rdi = ni,  %rsi = nj,  %rdx = nk,  %rcx = nl,
       %r8  = nm,  %r9  = E
   Stack arguments (in order): A, B, F, C, D, G
   ================================================================= */

        .text

/* -----------------------------------------------------------------
   MATMUL O, L, R, I, K, J, S
       O (I x J) = L (I x K) * R (K x J)          row-major doubles
   O is zeroed before accumulation, so it never reads O.
   L and R are only read.
   Clobbers : rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, ymm0-ymm5
   Therefore I, K, J and the pointer arguments must NOT live in those
   registers (they may be register or memory operands).
   S is a label-suffix used to make the local labels unique.
   ----------------------------------------------------------------- */
        .macro  MATMUL  O, L, R, I, K, J, S

        movq    \O, %rdi            /* rdi = base of output           */
        movq    \L, %rsi            /* rsi = base of left matrix      */
        movq    \J, %r11            /* r11 = number of columns (J)    */
        movq    \I, %rax            /* rax = row counter (I)          */
        vpxor   %ymm0, %ymm0, %ymm0 /* zero vector                    */

.Lrow\S:
        testq   %rax, %rax
        jz      .Lrowdone\S

        /* ---- clear the output row [rdi, rdi + 8*J) ---------------- */
        movq    %rdi, %r8
        movq    %r11, %r9
.Lz8\S:
        cmpq    $8, %r9
        jb      .Lz4\S
        vmovupd %ymm0, (%r8)
        vmovupd %ymm0, 32(%r8)
        addq    $64, %r8
        subq    $8, %r9
        jmp     .Lz8\S
.Lz4\S:
        cmpq    $4, %r9
        jb      .Lz1\S
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        subq    $4, %r9
.Lz1\S:
        testq   %r9, %r9
        jz      .Lzdone\S
        movq    $0, (%r8)           /* +0.0 == integer zero           */
        addq    $8, %r8
        decq    %r9
        jmp     .Lz1\S
.Lzdone\S:

        /* ---- k loop: out_row += L[i][k] * R[k][*] ---------------- */
        movq    \R, %r10            /* base of right matrix           */
        movq    \K, %rcx            /* k counter                      */
.Lkloop\S:
        testq   %rcx, %rcx
        jz      .Lkdone\S

        vbroadcastsd (%rsi), %ymm3  /* broadcast scalar L[i][k]       */

        movq    %rdi, %r8           /* destination row                */
        movq    %r10, %r9           /* source row R[k][*]             */
        movq    %r11, %rdx          /* element counter                */
.La8\S:
        cmpq    $8, %rdx
        jb      .La4\S
        vmovupd (%r8), %ymm1
        vmovupd 32(%r8), %ymm2
        vmovupd (%r9), %ymm4
        vmovupd 32(%r9), %ymm5
        vmulpd  %ymm3, %ymm4, %ymm4
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm1, %ymm4, %ymm1
        vaddpd  %ymm2, %ymm5, %ymm2
        vmovupd %ymm1, (%r8)
        vmovupd %ymm2, 32(%r8)
        addq    $64, %r8
        addq    $64, %r9
        subq    $8, %rdx
        jmp     .La8\S
.La4\S:
        cmpq    $4, %rdx
        jb      .La1\S
        vmovupd (%r8), %ymm1
        vmovupd (%r9), %ymm2
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm1
        vmovupd %ymm1, (%r8)
        addq    $32, %r8
        addq    $32, %r9
        subq    $4, %rdx
.La1\S:
        testq   %rdx, %rdx
        jz      .Ladone\S
        vmovsd  (%r8), %xmm1
        vmovsd  (%r9), %xmm2
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%r8)
        addq    $8, %r8
        addq    $8, %r9
        decq    %rdx
        jmp     .La1\S
.Ladone\S:

        addq    $8, %rsi                        /* next L[i][k]      */
        leaq    (%r10,%r11,8), %r10             /* next row of R     */
        decq    %rcx
        jmp     .Lkloop\S

.Lkdone\S:
        leaq    (%rdi,%r11,8), %rdi             /* next output row   */
        decq    %rax
        jmp     .Lrow\S

.Lrowdone\S:
        .endm


/* ================================================================= */
        .globl  mm3
        .type   mm3, @function
mm3:

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* sizes */
        movq    %rdi, %r12          /* ni  */
        movq    %rsi, %r13          /* nj  */
        movq    %rdx, %r14          /* nk  */
        movq    %rcx, %r15          /* nl  */
        movq    %r8,  %rbp          /* nm  */
        movq    %r9,  %rbx          /* E   (was in %r9) */

        /*
         * The six pushes move the incoming stack arguments by 6*8 = 48.
         * NOTE: E was in %r9, so the stack holds only six pointers:
         *    56(%rsp) = A      64(%rsp) = B      72(%rsp) = F
         *    80(%rsp) = C      88(%rsp) = D      96(%rsp) = G
         */

        /* E = A * B    (ni x nk) * (nk x nj)  ->  ni x nj */
        MATMUL  %rbx, 56(%rsp), 64(%rsp), %r12, %r14, %r13, a

        /* F = C * D    (nj x nm) * (nm x nl)  ->  nj x nl */
        MATMUL  72(%rsp), 80(%rsp), 88(%rsp), %r13, %rbp, %r15, b

        /* G = E * F    (ni x nj) * (nj x nl)  ->  ni x nl */
        MATMUL  96(%rsp), %rbx, 72(%rsp), %r12, %r13, %r15, c

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
