/* gemm.S -- C = alpha*A*B + beta*C   (row-major, runtime sizes)
 *
 *   void gemm(long ni, long nj, long nk, double alpha, double beta,
 *             double *C, const double *A, const double *B)
 *
 *   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 *
 * Strategy:
 *   1) C *= beta   (C is fully contiguous: ni*nj doubles)
 *   2) blocked over j (JB columns) and k (KB depth); inside a block a
 *      4x8 register micro-kernel accumulates A*B in ymm0..ymm7 and then
 *      does  C += alpha*acc.  Column remainders (1..3) use vmaskmovpd,
 *      row remainders (1..3) use a 1-row kernel.
 */

        .text
        .globl  gemm
        .type   gemm, @function

        .set    JB, 128                 /* column block (doubles) */
        .set    KB, 128                 /* depth block            */

/* ---------------- stack frame layout (relative to %rsp) --------------
 *   0  ni            8  nj           16  nk
 *  24  C            32  A            40  B
 *  48  lda = nk*8   56  ldb = ldc = nj*8
 *  64  alpha        72  3*lda
 *  88  jbw          96  Bpanel      104  Apanel     112  Cpanel
 * 120  jrem        128  krem        136  kbw        144  Bcol
 * ------------------------------------------------------------------- */

gemm:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $168, %rsp

        movq    %rdi, 0(%rsp)                   /* ni */
        movq    %rsi, 8(%rsp)                   /* nj */
        movq    %rdx, 16(%rsp)                  /* nk */
        movq    %rcx, 24(%rsp)                  /* C  */
        movq    %r8,  32(%rsp)                  /* A  */
        movq    %r9,  40(%rsp)                  /* B  */
        vmovsd  %xmm0, 64(%rsp)                 /* alpha */

        leaq    0(,%rdx,8), %rax
        movq    %rax, 48(%rsp)                  /* lda   = nk*8 */
        leaq    (%rax,%rax,2), %rax
        movq    %rax, 72(%rsp)                  /* 3*lda        */
        leaq    0(,%rsi,8), %rax
        movq    %rax, 56(%rsp)                  /* ldb = ldc    */

/* ------------------------- 1) C *= beta ---------------------------- */
        vbroadcastsd %xmm1, %ymm2
        movq    %rdi, %rax
        imulq   %rsi, %rax                      /* n = ni*nj */
        movq    %rcx, %r11                      /* p = C     */
        movq    %rax, %rdx
        shrq    $2, %rdx
        je      .Lscale_tail
.Lscale_loop:
        vmulpd  (%r11), %ymm2, %ymm3
        vmovupd %ymm3, (%r11)
        addq    $32, %r11
        decq    %rdx
        jne     .Lscale_loop
.Lscale_tail:
        andq    $3, %rax
        je      .Lscale_done
.Lscale_t1:
        vmulsd  (%r11), %xmm1, %xmm3
        vmovsd  %xmm3, (%r11)
        addq    $8, %r11
        decq    %rax
        jne     .Lscale_t1
.Lscale_done:
        vbroadcastsd 64(%rsp), %ymm15           /* ymm15 = alpha */

/* ----------------------- 2) blocked product ------------------------ */
        movq    8(%rsp), %rax
        movq    %rax, 120(%rsp)                 /* jrem  = nj */
        movq    24(%rsp), %rax
        movq    %rax, 112(%rsp)                 /* Cpanel = C */
        movq    40(%rsp), %rax
        movq    %rax, 144(%rsp)                 /* Bcol   = B */

.Ljb_loop:
        movq    120(%rsp), %rax                 /* jrem */
        testq   %rax, %rax
        je      .Lall_done
        movq    $JB, %rdx
        cmpq    %rdx, %rax
        cmovb   %rax, %rdx                      /* jbw = min(JB,jrem) */
        movq    %rdx, 88(%rsp)

        movq    16(%rsp), %rax
        movq    %rax, 128(%rsp)                 /* krem   = nk */
        movq    32(%rsp), %rax
        movq    %rax, 104(%rsp)                 /* Apanel = A  */
        movq    144(%rsp), %rax
        movq    %rax, 96(%rsp)                  /* Bpanel = Bcol */

.Lkb_loop:
        movq    128(%rsp), %rax                 /* krem */
        testq   %rax, %rax
        je      .Lkb_done
        movq    $KB, %r11
        cmpq    %r11, %rax
        cmovb   %rax, %r11                      /* kbw = min(KB,krem) */
        movq    %r11, 136(%rsp)

        movq    104(%rsp), %rbp                 /* A row ptr   */
        movq    112(%rsp), %r13                 /* C row ptr   */
        movq    0(%rsp), %r12                   /* rows left   */
        movq    56(%rsp), %r14                  /* ldb = ldc   */
        movq    48(%rsp), %r15                  /* lda         */
        movq    72(%rsp), %rbx                  /* 3*lda       */

/* ------------------------------ i loop ---------------------------- */
.Li_loop:
        cmpq    $4, %r12
        jb      .Li_rem

        movq    96(%rsp), %rsi                  /* B block ptr */
        movq    %r13, %rdi                      /* C ptr       */
        movq    88(%rsp), %r10                  /* cols left   */

/* ---------------------- 4 rows x 8 columns ------------------------ */
.Lj8_4:
        cmpq    $8, %r10
        jb      .Ljt_4

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        movq    %rbp, %rax                      /* A */
        movq    %rsi, %rcx                      /* B */
        movq    %r11, %rdx                      /* k count */
.Lk8_4:
        vmovupd (%rcx), %ymm8
        vmovupd 32(%rcx), %ymm9
        vbroadcastsd (%rax), %ymm10
        vbroadcastsd (%rax,%r15), %ymm11
        vfmadd231pd %ymm8, %ymm10, %ymm0
        vfmadd231pd %ymm9, %ymm10, %ymm1
        vbroadcastsd (%rax,%r15,2), %ymm12
        vfmadd231pd %ymm8, %ymm11, %ymm2
        vfmadd231pd %ymm9, %ymm11, %ymm3
        vbroadcastsd (%rax,%rbx), %ymm13
        vfmadd231pd %ymm8, %ymm12, %ymm4
        vfmadd231pd %ymm9, %ymm12, %ymm5
        vfmadd231pd %ymm8, %ymm13, %ymm6
        vfmadd231pd %ymm9, %ymm13, %ymm7
        addq    $8, %rax
        addq    %r14, %rcx
        decq    %rdx
        jne     .Lk8_4

        movq    %rdi, %r8
        vmovupd (%r8), %ymm8
        vmovupd 32(%r8), %ymm9
        vfmadd231pd %ymm0, %ymm15, %ymm8
        vfmadd231pd %ymm1, %ymm15, %ymm9
        vmovupd %ymm8, (%r8)
        vmovupd %ymm9, 32(%r8)
        addq    %r14, %r8
        vmovupd (%r8), %ymm8
        vmovupd 32(%r8), %ymm9
        vfmadd231pd %ymm2, %ymm15, %ymm8
        vfmadd231pd %ymm3, %ymm15, %ymm9
        vmovupd %ymm8, (%r8)
        vmovupd %ymm9, 32(%r8)
        addq    %r14, %r8
        vmovupd (%r8), %ymm8
        vmovupd 32(%r8), %ymm9
        vfmadd231pd %ymm4, %ymm15, %ymm8
        vfmadd231pd %ymm5, %ymm15, %ymm9
        vmovupd %ymm8, (%r8)
        vmovupd %ymm9, 32(%r8)
        addq    %r14, %r8
        vmovupd (%r8), %ymm8
        vmovupd 32(%r8), %ymm9
        vfmadd231pd %ymm6, %ymm15, %ymm8
        vfmadd231pd %ymm7, %ymm15, %ymm9
        vmovupd %ymm8, (%r8)
        vmovupd %ymm9, 32(%r8)

        addq    $64, %rsi
        addq    $64, %rdi
        subq    $8, %r10
        jmp     .Lj8_4

/* ------------- 4 rows x (1..4) columns, masked -------------------- */
.Ljt_4:
        testq   %r10, %r10
        je      .Li4_next
        movq    $4, %r9
        cmpq    %r9, %r10
        cmovb   %r10, %r9                       /* w = min(4,cols) */
        leaq    .Lmaskdata(%rip), %rax
        movq    $4, %rdx
        subq    %r9, %rdx
        vmovupd (%rax,%rdx,8), %ymm14           /* lane mask */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rbp, %rax
        movq    %rsi, %rcx
        movq    %r11, %rdx
.Lkm_4:
        vmaskmovpd (%rcx), %ymm14, %ymm8
        vbroadcastsd (%rax), %ymm10
        vbroadcastsd (%rax,%r15), %ymm11
        vbroadcastsd (%rax,%r15,2), %ymm12
        vbroadcastsd (%rax,%rbx), %ymm13
        vfmadd231pd %ymm8, %ymm10, %ymm0
        vfmadd231pd %ymm8, %ymm11, %ymm1
        vfmadd231pd %ymm8, %ymm12, %ymm2
        vfmadd231pd %ymm8, %ymm13, %ymm3
        addq    $8, %rax
        addq    %r14, %rcx
        decq    %rdx
        jne     .Lkm_4

        movq    %rdi, %r8
        vmaskmovpd (%r8), %ymm14, %ymm8
        vfmadd231pd %ymm0, %ymm15, %ymm8
        vmaskmovpd %ymm8, %ymm14, (%r8)
        addq    %r14, %r8
        vmaskmovpd (%r8), %ymm14, %ymm8
        vfmadd231pd %ymm1, %ymm15, %ymm8
        vmaskmovpd %ymm8, %ymm14, (%r8)
        addq    %r14, %r8
        vmaskmovpd (%r8), %ymm14, %ymm8
        vfmadd231pd %ymm2, %ymm15, %ymm8
        vmaskmovpd %ymm8, %ymm14, (%r8)
        addq    %r14, %r8
        vmaskmovpd (%r8), %ymm14, %ymm8
        vfmadd231pd %ymm3, %ymm15, %ymm8
        vmaskmovpd %ymm8, %ymm14, (%r8)

        leaq    0(,%r9,8), %rax
        addq    %rax, %rsi
        addq    %rax, %rdi
        subq    %r9, %r10
        jmp     .Ljt_4

.Li4_next:
        leaq    (%rbp,%r15,4), %rbp
        leaq    (%r13,%r14,4), %r13
        subq    $4, %r12
        jmp     .Li_loop

/* ------------------------ remaining rows -------------------------- */
.Li_rem:
        testq   %r12, %r12
        je      .Li_done
.Li1_loop:
        movq    96(%rsp), %rsi
        movq    %r13, %rdi
        movq    88(%rsp), %r10
.Lj8_1:
        cmpq    $8, %r10
        jb      .Ljt_1

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %rbp, %rax
        movq    %rsi, %rcx
        movq    %r11, %rdx
.Lk8_1:
        vbroadcastsd (%rax), %ymm10
        vmovupd (%rcx), %ymm8
        vmovupd 32(%rcx), %ymm9
        vfmadd231pd %ymm8, %ymm10, %ymm0
        vfmadd231pd %ymm9, %ymm10, %ymm1
        addq    $8, %rax
        addq    %r14, %rcx
        decq    %rdx
        jne     .Lk8_1

        vmovupd (%rdi), %ymm8
        vmovupd 32(%rdi), %ymm9
        vfmadd231pd %ymm0, %ymm15, %ymm8
        vfmadd231pd %ymm1, %ymm15, %ymm9
        vmovupd %ymm8, (%rdi)
        vmovupd %ymm9, 32(%rdi)

        addq    $64, %rsi
        addq    $64, %rdi
        subq    $8, %r10
        jmp     .Lj8_1

.Ljt_1:
        testq   %r10, %r10
        je      .Li1_next
        movq    $4, %r9
        cmpq    %r9, %r10
        cmovb   %r10, %r9
        leaq    .Lmaskdata(%rip), %rax
        movq    $4, %rdx
        subq    %r9, %rdx
        vmovupd (%rax,%rdx,8), %ymm14

        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rbp, %rax
        movq    %rsi, %rcx
        movq    %r11, %rdx
.Lkm_1:
        vbroadcastsd (%rax), %ymm10
        vmaskmovpd (%rcx), %ymm14, %ymm8
        vfmadd231pd %ymm8, %ymm10, %ymm0
        addq    $8, %rax
        addq    %r14, %rcx
        decq    %rdx
        jne     .Lkm_1

        vmaskmovpd (%rdi), %ymm14, %ymm8
        vfmadd231pd %ymm0, %ymm15, %ymm8
        vmaskmovpd %ymm8, %ymm14, (%rdi)

        leaq    0(,%r9,8), %rax
        addq    %rax, %rsi
        addq    %rax, %rdi
        subq    %r9, %r10
        jmp     .Ljt_1

.Li1_next:
        addq    %r15, %rbp
        addq    %r14, %r13
        decq    %r12
        jne     .Li1_loop

.Li_done:
/* ------------------------ next k block ---------------------------- */
        movq    136(%rsp), %r11                 /* kbw */
        movq    %r11, %rax
        shlq    $3, %rax
        addq    %rax, 104(%rsp)                 /* Apanel += kbw*8   */
        movq    56(%rsp), %rdx
        imulq   %r11, %rdx
        addq    %rdx, 96(%rsp)                  /* Bpanel += kbw*ldb */
        subq    %r11, 128(%rsp)                 /* krem   -= kbw     */
        jmp     .Lkb_loop

.Lkb_done:
/* ------------------------ next j block ---------------------------- */
        movq    88(%rsp), %rax                  /* jbw */
        subq    %rax, 120(%rsp)                 /* jrem -= jbw */
        shlq    $3, %rax
        addq    %rax, 112(%rsp)                 /* Cpanel += jbw*8 */
        addq    %rax, 144(%rsp)                 /* Bcol   += jbw*8 */
        jmp     .Ljb_loop

.Lall_done:
        vzeroupper
        addq    $168, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   gemm, .-gemm

        .section .rodata
        .align  32
.Lmaskdata:
        .quad   -1, -1, -1, -1
        .quad   0, 0, 0, 0

        .section .note.GNU-stack,"",@progbits
