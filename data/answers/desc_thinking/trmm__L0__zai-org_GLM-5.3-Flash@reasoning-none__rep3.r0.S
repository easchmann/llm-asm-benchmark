/* call-id: 399929 */
/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * A : m x m unit lower triangular (row-major); only elements (k,i), k>i, are read.
 * B : m x n row-major, overwritten with
 *
 *     B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
 *
 * Rows are processed in increasing order i; every row i is computed from the
 * not-yet-modified rows below it (exactly like the reference loop), so the
 * in-place update is safe.
 *
 * ISA: SSE2 + AVX (no AVX-512, no FMA).  GNU as, AT&T syntax, SysV ABI.
 *
 * Register map (64-bit):
 *   %rdi m  %rsi n  %rdx A  %rcx B
 *   %r8  i              %rbp 8*i*n  (byte offset of row i in B)
 *   %r12 8*j            %r13 &B[i*n+j] (current stripe of row i)
 *   %r9  &A[k*m+i]      %r10 &B[k*n+j] %r11 k counter %rbx stripe counter
 *   %r14 8*m            %r15 8*n      %rax scratch
 * Vector:
 *   %ymm0 alpha  %ymm1 weight  %ymm2 input row  %ymm3 product
 *   %ymm4-7 accumulators (16-wide kernel)  %ymm8 accumulator (4-wide/tail)
 *   %ymm13 tail mask  %ymm14/{0..3}  %ymm15 (n mod 4)
 * Stack: 0(%rsp)=c16=n/16, 8(%rsp)=c4=(n%16)/4, 16(%rsp)=t=n%4
 */
        .text
        .globl  trmm
        .type   trmm, @function

        .section .rodata
        .p2align 5
.Lcv:                        /* {0.0, 1.0, 2.0, 3.0} */
        .quad   0x0000000000000000
        .quad   0x3ff0000000000000
        .quad   0x4000000000000000
        .quad   0x4008000000000000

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

        /* %ymm0 = alpha in all four lanes */
        vmovsd  %xmm0, (%rsp)
        vbroadcastsd (%rsp), %ymm0

        movq    %rdi, %r14
        shlq    $3, %r14                 /* %r14 = 8*m  (A column stride)  */
        movq    %rsi, %r15
        shlq    $3, %r15                 /* %r15 = 8*n  (B row stride)     */

        /* %ymm13 = tail mask: lane set  <=>  lane index < (n mod 4) */
        movq    %rsi, %rax
        andq    $3, %rax
        cvtsi2sdq %rax, %xmm1
        vmovsd  %xmm1, 16(%rsp)
        vbroadcastsd 16(%rsp), %ymm15
        vmovupd .Lcv(%rip), %ymm14
        vcmppd  $17, %ymm14, %ymm15, %ymm13   /* _CMP_LT_OQ: idx < t      */
        movq    %rax, 16(%rsp)           /* keep t for the per-row test    */

        /* stripe counts (same for every row) */
        movq    %rsi, %rax
        shrq    $4, %rax
        movq    %rax, (%rsp)             /* c16 = n / 16                   */
        movq    %rsi, %rax
        shrq    $2, %rax
        andq    $3, %rax
        movq    %rax, 8(%rsp)            /* c4  = (n mod 16) / 4           */

        /* ---- row loop: %r8 = i, %rbp = 8*i*n ---- */
        xorl    %r8d, %r8d
        xorl    %ebp, %ebp
.Lrow:
        xorl    %r12d, %r12d             /* %r12 = 8*j (column byte offset) */

        /* ================= 16-wide stripes (4 x 4 doubles) ============ */
        movq    (%rsp), %rbx
        testq   %rbx, %rbx
        jz      .Lwide4
.Ls16:
        leaq    (%rcx,%rbp), %r13
        addq    %r12, %r13               /* %r13 = &B[i*n + j]             */
        movq    %r8, %rax
        incq    %rax
        imulq   %rdi, %rax               /* (i+1)*m                        */
        addq    %r8, %rax                /* (i+1)*m + i                    */
        leaq    (%rdx,%rax,8), %r9       /* %r9  = &A[(i+1)*m + i]         */
        leaq    (%r13,%r15), %r10        /* %r10 = &B[(i+1)*n + j]         */

        vmovupd (%r13), %ymm4            /* acc0 = B[i][j .. j+3]          */
        vmovupd 32(%r13), %ymm5
        vmovupd 64(%r13), %ymm6
        vmovupd 96(%r13), %ymm7

        movq    %rdi, %r11
        subq    %r8, %r11
        decq    %r11                     /* %r11 = m-1-i                   */
        testq   %r11, %r11
        jz      .Lsc16
.Lk16:
        vbroadcastsd (%r9), %ymm1        /* A[k][i]                        */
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
        vmulpd  %ymm0, %ymm4, %ymm4      /* * alpha                        */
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

        /* ================= 4-wide stripes ============================= */
.Lwide4:
        movq    8(%rsp), %rbx
        testq   %rbx, %rbx
        jz      .Ltailchk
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

        /* ================= masked tail (t = n mod 4 columns) ========== */
.Ltailchk:
        movq    16(%rsp), %rax
        testq   %rax, %rax
        jz      .Lnext
.LsT:
        leaq    (%rcx,%rbp), %r13
        addq    %r12, %r13
        movq    %r8, %rax
        incq    %rax
        imulq   %rdi, %rax
        addq    %r8, %rax
        leaq    (%rdx,%rax,8), %r9
        leaq    (%r13,%r15), %r10
        vmaskmovpd (%r13), %ymm13, %ymm8      /* masked lanes load as 0   */
        movq    %rdi, %r11
        subq    %r8, %r11
        decq    %r11
        testq   %r11, %r11
        jz      .LscT
.LkT:
        vbroadcastsd (%r9), %ymm1
        vmaskmovpd (%r10), %ymm13, %ymm2
        vmulpd  %ymm1, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm8, %ymm8
        addq    %r14, %r9
        addq    %r15, %r10
        decq    %r11
        jnz     .LkT
.LscT:
        vmulpd  %ymm0, %ymm8, %ymm8
        vmaskmovpd %ymm8, %ymm13, (%r13)      /* store only valid lanes   */

        /* ================= advance to next row ======================== */
.Lnext:
        addq    %r15, %rbp
        incq    %r8
        cmpq    %rdi, %r8
        jb      .Lrow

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
