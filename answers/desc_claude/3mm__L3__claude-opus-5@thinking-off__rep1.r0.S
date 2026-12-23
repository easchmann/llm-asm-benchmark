    .text
    .globl  mm3
    .type   mm3, @function

/* ---------------------------------------------------------------
   Macro: matmul  M, K, N, Cptr, Aptr, Bptr
   Computes C = A*B where A is M x K, B is K x N, C is M x N,
   all row-major.  Registers used are fixed; see below.

   Inputs (must be set up by caller of the macro):
     %r8  = M        (rows of A / rows of C)
     %r9  = K        (cols of A / rows of B)
     %r10 = N        (cols of B / cols of C)
     %r11 = A base pointer
     %rbx = B base pointer
     %rbp = C base pointer
   Clobbers: rax, rcx, rdx, rsi, rdi, r12, r13, r14, r15, xmm/ymm
   --------------------------------------------------------------- */
.macro MATMUL tag
        /* byte strides */
        movq    %r10, %r14
        shlq    $3, %r14            /* r14 = N*8 = row stride of B and C */
        movq    %r9,  %r15
        shlq    $3, %r15            /* r15 = K*8 = row stride of A */

        movq    %rbp, %r12          /* r12 = &C[i][0] */
        movq    %r11, %r13          /* r13 = &A[i][0] */
        xorq    %rsi, %rsi          /* i = 0 */

.Lrow_\tag:
        /* ---- zero C row: r12[0 .. N-1] ---- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorq    %rax, %rax
        movq    %r10, %rcx
        andq    $-16, %rcx          /* rcx = N rounded down to 16 */
        je      .Lzskip16_\tag
.Lzloop16_\tag:
        vmovupd %ymm0, (%r12,%rax,8)
        vmovupd %ymm0, 32(%r12,%rax,8)
        vmovupd %ymm0, 64(%r12,%rax,8)
        vmovupd %ymm0, 96(%r12,%rax,8)
        addq    $16, %rax
        cmpq    %rcx, %rax
        jb      .Lzloop16_\tag
.Lzskip16_\tag:
        cmpq    %r10, %rax
        jae     .Lzdone_\tag
.Lzloop1_\tag:
        movq    $0, (%r12,%rax,8)
        incq    %rax
        cmpq    %r10, %rax
        jb      .Lzloop1_\tag
.Lzdone_\tag:

        /* ---- for p = 0 .. K-1 : C_row += A[i][p] * B_row_p ---- */
        movq    %rbx, %rdi          /* rdi = &B[p][0] */
        xorq    %rdx, %rdx          /* p = 0 */
.Lp_\tag:
        vbroadcastsd (%r13,%rdx,8), %ymm1   /* a = A[i][p] */
        vxorpd  %ymm2, %ymm2, %ymm2
        vcmpneqpd %ymm2, %ymm1, %ymm2
        vmovmskpd %ymm2, %eax
        testl   %eax, %eax
        jz      .Lpnext_\tag        /* skip if a == 0 */

        xorq    %rax, %rax
        movq    %r10, %rcx
        andq    $-8, %rcx
        je      .Lskip8_\tag
.Lloop8_\tag:
        vmovupd (%rdi,%rax,8),   %ymm3
        vmovupd 32(%rdi,%rax,8), %ymm4
        vmulpd  %ymm1, %ymm3, %ymm3
        vmulpd  %ymm1, %ymm4, %ymm4
        vaddpd  (%r12,%rax,8),   %ymm3, %ymm3
        vaddpd  32(%r12,%rax,8), %ymm4, %ymm4
        vmovupd %ymm3, (%r12,%rax,8)
        vmovupd %ymm4, 32(%r12,%rax,8)
        addq    $8, %rax
        cmpq    %rcx, %rax
        jb      .Lloop8_\tag
.Lskip8_\tag:
        movq    %r10, %rcx
        andq    $-4, %rcx
        cmpq    %rcx, %rax
        jae     .Lskip4_\tag
.Lloop4_\tag:
        vmovupd (%rdi,%rax,8), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%r12,%rax,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r12,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lloop4_\tag
.Lskip4_\tag:
        cmpq    %r10, %rax
        jae     .Lptail_done_\tag
.Lloop1_\tag:
        vmovsd  (%rdi,%rax,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%r12,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r12,%rax,8)
        incq    %rax
        cmpq    %r10, %rax
        jb      .Lloop1_\tag
.Lptail_done_\tag:

.Lpnext_\tag:
        addq    %r14, %rdi          /* next row of B */
        incq    %rdx
        cmpq    %r9, %rdx
        jb      .Lp_\tag

        /* ---- next row ---- */
        addq    %r14, %r12          /* next row of C */
        addq    %r15, %r13          /* next row of A */
        incq    %rsi
        cmpq    %r8, %rsi
        jb      .Lrow_\tag
.endm


/* ---------------------------------------------------------------
   void mm3(long ni, long nj, long nk, long nl, long nm,
            double *E, const double *A, const double *B,
            double *F, const double *C, const double *D,
            double *G)

   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm,
   r9 = E,
   stack:  8(%rsp) = A
          16(%rsp) = B
          24(%rsp) = F
          32(%rsp) = C
          40(%rsp) = D
          48(%rsp) = G
   --------------------------------------------------------------- */
mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $72, %rsp
        /* after: return addr at 112(%rsp); stack args from 120(%rsp) */

        /* save scalar sizes */
        movq    %rdi, 0(%rsp)       /* ni */
        movq    %rsi, 8(%rsp)       /* nj */
        movq    %rdx, 16(%rsp)      /* nk */
        movq    %rcx, 24(%rsp)      /* nl */
        movq    %r8,  32(%rsp)      /* nm */
        movq    %r9,  40(%rsp)      /* E  */

        movq    120(%rsp), %rax     /* A */
        movq    %rax, 48(%rsp)
        movq    128(%rsp), %rax     /* B */
        movq    %rax, 56(%rsp)
        movq    136(%rsp), %rax     /* F */
        movq    %rax, 64(%rsp)
        /* C at 144(%rsp), D at 152(%rsp), G at 160(%rsp) */

        /* ---------------- E = A * B  (ni x nk) * (nk x nj) ---------------- */
        movq    0(%rsp),  %r8       /* M = ni */
        movq    16(%rsp), %r9       /* K = nk */
        movq    8(%rsp),  %r10      /* N = nj */
        movq    48(%rsp), %r11      /* A */
        movq    56(%rsp), %rbx      /* B */
        movq    40(%rsp), %rbp      /* E */
        MATMUL  ab

        /* ---------------- F = C * D  (nj x nm) * (nm x nl) ---------------- */
        movq    8(%rsp),   %r8      /* M = nj */
        movq    32(%rsp),  %r9      /* K = nm */
        movq    24(%rsp),  %r10     /* N = nl */
        movq    144(%rsp), %r11     /* C */
        movq    152(%rsp), %rbx     /* D */
        movq    64(%rsp),  %rbp     /* F */
        MATMUL  cd

        /* ---------------- G = E * F  (ni x nj) * (nj x nl) ---------------- */
        movq    0(%rsp),   %r8      /* M = ni */
        movq    8(%rsp),   %r9      /* K = nj */
        movq    24(%rsp),  %r10     /* N = nl */
        movq    40(%rsp),  %r11     /* E */
        movq    64(%rsp),  %rbx     /* F */
        movq    160(%rsp), %rbp     /* G */
        MATMUL  ef

        vzeroupper
        addq    $72, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
