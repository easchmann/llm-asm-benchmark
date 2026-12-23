/* call-id: 448684 */
/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *     for (i = 0; i < m; i++)
 *         for (j = 0; j < n; j++) {
 *             for (k = i+1; k < m; k++)
 *                 B[i*n+j] += A[k*m+i] * B[k*n+j];
 *             B[i*n+j] = alpha * B[i*n+j];
 *         }
 *
 * A: m x m unit lower triangular, row major; only A[k][i] with k > i is
 * read.  B: m x n row major, updated in place.  Rows go in increasing
 * order i and row i reads only rows k > i, which still hold their
 * original values at that time, so the in place update is safe.
 *
 * Per row (n >= 4): a head group of t = n mod 4 columns at j = 0 done
 * with 4 lanes plus a masked store (only lanes 0..t-1 are written), then
 * c16 = n/16 groups of 16 columns and c4 groups of 4 columns covering
 * columns t..n-1 exactly.  Since n >= 4, every lane of the head group
 * reads a valid column of a valid row, and the masked store never
 * reaches column t-1 + 1 <= n-1, so no access ever leaves A or B.
 * For n <= 3 everything is plain scalar doubles.
 *
 * The earlier version failed because its tail mask had inverted
 * polarity (it selected lanes with index > t), leaving columns unwritten
 * and writing outside the array; that is fixed here.
 *
 * GNU assembler, AT&T syntax, System V ABI.  AVX + AVX2 only
 * (no AVX-512, no FMA, no calls).
 *
 * Registers:
 *   %rdi m  %rsi n  %rdx A  %rcx B      %ymm0 alpha broadcast
 *   %r8  i     %rbp 8*i*n    %r12 8*j   %r13 &B[i*n+j]
 *   %r9  &A[k*m+i]   %r10 &B[k*n+j]  %r11 k count  %rbx group count
 *   %r14 8*m  %r15 8*n  %rax scratch
 *   %ymm1 weight  %ymm2 input  %ymm3 product  %ymm4-7 acc (16 lanes)
 *   %ymm8 acc (4 lanes, head)  %ymm13 head mask  %xmm14/15 scratch
 * Stack: 0(%rsp) = t = n mod 4, 8(%rsp) = c16 = n/16, 16(%rsp) = c4
 */
        .text
        .globl  trmm
        .type   trmm, @function

        .section .rodata
        .p2align 4
.Lidx:                          /* dword lane indices 0,1,2,3 */
        .long   0
        .long   1
        .long   2
        .long   3

        .text
        .p2align 4
trmm:
        pushq   %r15
        pushq   %r14
        pushq   %r13
        pushq   %r12
        pushq   %rbx
        pushq   %rbp
        subq    $24, %rsp

        /* %ymm0 = alpha in every lane; %xmm0 lane 0 keeps alpha as well */
        vbroadcastsd    %xmm0, %ymm0

        movq    %rdi, %r14
        shlq    $3, %r14                    /* %r14 = 8*m  (A row stride) */
        movq    %rsi, %r15
        shlq    $3, %r15                    /* %r15 = 8*n  (B row stride) */

        cmpq    $3, %rsi
        ja      .Lvector                    /* n >= 4: vector kernel      */

        /* =================== n <= 3: scalar doubles ==================== */
        vzeroupper
        xorl    %r8d, %r8d                  /* i = 0                      */
        xorl    %ebp, %ebp                  /* 8*i*n = 0                  */
.Lsrow:
        xorl    %r12d, %r12d                /* 8*j = 0                    */
.Lscol:
        leaq    (%rcx,%rbp), %r13
        addq    %r12, %r13                  /* %r13 = &B[i*n+j]           */
        movsd   (%r13), %xmm8               /* acc = B[i][j]              */
        movq    %r8, %rax
        incq    %rax
        imulq   %rdi, %rax                  /* (i+1)*m                    */
        addq    %r8, %rax                   /* (i+1)*m + i                */
        leaq    (%rdx,%rax,8), %r9          /* %r9  = &A[(i+1)*m+i]       */
        leaq    (%r13,%r15), %r10           /* %r10 = &B[(i+1)*n+j]       */
        movq    %rdi, %r11
        subq    %r8, %r11
        decq    %r11                        /* %r11 = m-1-i k iterations  */
        testq   %r11, %r11
        jz      .Lssc
.Lsk:
        movsd   (%r9), %xmm1                /* A[k][i]                    */
        movsd   (%r10), %xmm2               /* B[k][j]                    */
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm8
        addq    %r14, %r9
        addq    %r15, %r10
        decq    %r11
        jnz     .Lsk
.Lssc:
        mulsd   %xmm0, %xmm8                /* acc *= alpha               */
        movsd   %xmm8, (%r13)
        addq    $8, %r12
        cmpq    %r15, %r12
        jb      .Lscol
        addq    %r15, %rbp
        incq    %r8
        cmpq    %rdi, %r8
        jb      .Lsrow
        jmp     .Ldone

        /* ================== n >= 4: vector kernel ====================== */
.Lvector:
        /* head mask: lane i set  <=>  i < t,  t = n mod 4                */
        movq    %rsi, %rax
        andq    $3, %rax
        movq    %rax, (%rsp)                /* t = n mod 4                */
        vmovd   %eax, %xmm15
        vpbroadcastd %xmm15, %xmm15          /* t in every dword           */
        vmovdqu .Lidx(%rip), %xmm14          /* indices 0,1,2,3            */
        vpcmpgtd %xmm14, %xmm15, %xmm13      /* dword lanes: t > index     */
        vpmovsxdq %xmm13, %ymm13             /* 64-bit lane mask           */

        /* group counts for the rest of every row */
        movq    %rsi, %rax
        shrq    $4, %rax
        movq    %rax, 8(%rsp)               /* c16 = n / 16               */
        movq    %rsi, %rax
        shrq    $2, %rax
        andq    $3, %rax
        movq    %rax, 16(%rsp)              /* c4  = (n mod 16) / 4       */

        xorl    %r8d, %r8d                  /* i = 0                      */
        xorl    %ebp, %ebp                  /* 8*i*n = 0                  */
.Lrow:

        /* ------- head: t = n mod 4 columns at j = 0, masked store ------ */
        movq    (%rsp), %rax
        testq   %rax, %rax
        jz      .Lnohead
        leaq    (%rcx,%rbp), %r13           /* j = 0                      */
        movq    %r8, %rax
        incq    %rax
        imulq   %rdi, %rax
        addq    %r8, %rax
        leaq    (%rdx,%rax,8), %r9          /* %r9 = &A[(i+1)*m+i]        */
        leaq    (%r13,%r15), %r10           /* %r10 = &B[(i+1)*n+j]       */
        vmovupd (%r13), %ymm8               /* acc = B[i][0..3]           */
        movq    %rdi, %r11
        subq    %r8, %r11
        decq    %r11
        testq   %r11, %r11
        jz      .LscH
.LkH:
        vbroadcastsd (%r9), %ymm1           /* A[k][i]                    */
        vmovupd (%r10), %ymm2               /* B[k][0..3] (valid: n >= 4) */
        vmulpd  %ymm1, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm8, %ymm8
        addq    %r14, %r9
        addq    %r15, %r10
        decq    %r11
        jnz     .LkH
.LscH:
        vmulpd  %ymm0, %ymm8, %ymm8         /* *= alpha                   */
        vmaskmovpd %ymm8, %ymm13, (%r13)    /* store lanes 0..t-1 only    */
.Lnohead:
        movq    (%rsp), %rax
        shlq    $3, %rax
        movq    %rax, %r12                  /* %r12 = 8*t                 */

        /* --------------- 16 column groups (4 x 4 lanes) ---------------- */
        movq    8(%rsp), %rbx
        testq   %rbx, %rbx
        jz      .Lg4
.Ls16:
        leaq    (%rcx,%rbp), %r13
        addq    %r12, %r13                  /* %r13 = &B[i*n+j]           */
        movq    %r8, %rax
        incq    %rax
        imulq   %rdi, %rax
        addq    %r8, %rax
        leaq    (%rdx,%rax,8), %r9          /* %r9 = &A[(i+1)*m+i]        */
        leaq    (%r13,%r15), %r10           /* %r10 = &B[(i+1)*n+j]       */
        vmovupd (%r13), %ymm4
        vmovupd 32(%r13), %ymm5
        vmovupd 64(%r13), %ymm6
        vmovupd 96(%r13), %ymm7
        movq    %rdi, %r11
        subq    %r8, %r11
        decq    %r11
        testq   %r11, %r11
        jz      .Lsc16
.Lk16:
        vbroadcastsd (%r9), %ymm1
        vmovupd (%r10), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm4
        vmovupd 32(%r10), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm5, %ymm5
        vmovupd 64(%r10), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm6, %ymm6
        vmovupd 96(%r10), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm7, %ymm7
        addq    %r14, %r9
        addq    %r15, %r10
        decq    %r11
        jnz     .Lk16
.Lsc16:
        vmulpd  %ymm0, %ymm4, %ymm4
        vmulpd  %ymm0, %ymm5, %ymm5
        vmulpd  %ymm0, %ymm6, %ymm6
        vmulpd  %ymm0, %ymm7, %ymm7
        vmovupd %ymm4, (%r13)
        vmovupd %ymm5, 32(%r13)
        vmovupd %ymm6, 64(%r13)
        vmovupd %ymm7, 96(%r13)
        addq    $128, %r12
        decq    %rbx
        jnz     .Ls16

        /* -------------------- 4 column groups -------------------------- */
.Lg4:
        movq    16(%rsp), %rbx
        testq   %rbx, %rbx
        jz      .Lnext
.Ls4:
        leaq    (%rcx,%rbp), %r13
        addq    %r12, %r13
        movq    %r8, %rax
        incq    %rax
        imulq   %rdi, %rax
        addq    %r8, %rax
        leaq    (%rdx,%rax,8), %r9
        leaq    (%r13,%r15), %r10
        vmovupd (%r13), %ymm8
        movq    %rdi, %r11
        subq    %r8, %r11
        decq    %r11
        testq   %r11, %r11
        jz      .Lsc4
.Lk4:
        vbroadcastsd (%r9), %ymm1
        vmovupd (%r10), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm8, %ymm8
        addq    %r14, %r9
        addq    %r15, %r10
        decq    %r11
        jnz     .Lk4
.Lsc4:
        vmulpd  %ymm0, %ymm8, %ymm8
        vmovupd %ymm8, (%r13)
        addq    $32, %r12
        decq    %rbx
        jnz     .Ls4

        /* ---------------------- next row ------------------------------- */
.Lnext:
        addq    %r15, %rbp
        incq    %r8
        cmpq    %rdi, %r8
        jb      .Lrow

.Ldone:
        vzeroupper
        addq    $24, %rsp
        popq    %rbp
        popq    %rbx
        popq    %r12
        popq    %r13
        popq    %r14
        popq    %r15
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
