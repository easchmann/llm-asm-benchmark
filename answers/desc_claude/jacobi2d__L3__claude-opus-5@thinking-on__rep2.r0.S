/* jacobi2d: Polybench-style 2-D Jacobi stencil, x86-64 / AVX
 *
 *   void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++)
 *         for (j = 1; j < n-1; j++)
 *           B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]);
 *       for (i = 1; i < n-1; i++)
 *         for (j = 1; j < n-1; j++)
 *           A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]);
 *   }
 *
 * Register allocation (after prologue):
 *   %r15 = tsteps counter      %r14 = n
 *   %r13 = A                   %r12 = B
 *   %rbx = m = n-2 (elements per interior row)
 *   %rbp = n*8 (row stride in bytes)
 *   %r8  = src row i           %rdi = src row i-1   %rsi = src row i+1
 *   %r9  = dst row i           %r10 = row counter   %r11 = byte offset of j-1
 *   %rcx = remaining elements in row
 *   %ymm15 = { 0.2, 0.2, 0.2, 0.2 }
 */

        .text

/* ---------------------------------------------------------------- */
/* One full sweep: dst interior = stencil(src)                      */
/* \s = src base register, \d = dst base register                   */
/* ---------------------------------------------------------------- */
        .macro  SWEEP s, d
        lea     (\s,%rbp), %r8          /* src row 1            */
        lea     (\d,%rbp), %r9          /* dst row 1            */
        mov     \s, %rdi                /* src row 0  (i-1)     */
        lea     (%r8,%rbp), %rsi        /* src row 2  (i+1)     */
        mov     %rbx, %r10              /* n-2 interior rows    */

.Lrow\@:
        xor     %r11, %r11              /* j-1 == 0             */
        mov     %rbx, %rcx              /* elements left in row */

        cmp     $8, %rcx
        jl      .Lv4chk\@

        /* ---- 8 doubles (2 x ymm) per iteration ---- */
.Lv8\@:
        vmovupd 8(%r8,%r11), %ymm0              /* A[i][j]      */
        vmovupd 40(%r8,%r11), %ymm1
        vaddpd  (%r8,%r11), %ymm0, %ymm0        /* A[i][j-1]    */
        vaddpd  32(%r8,%r11), %ymm1, %ymm1
        vaddpd  16(%r8,%r11), %ymm0, %ymm0      /* A[i][j+1]    */
        vaddpd  48(%r8,%r11), %ymm1, %ymm1
        vaddpd  8(%rsi,%r11), %ymm0, %ymm0      /* A[i+1][j]    */
        vaddpd  40(%rsi,%r11), %ymm1, %ymm1
        vaddpd  8(%rdi,%r11), %ymm0, %ymm0      /* A[i-1][j]    */
        vaddpd  40(%rdi,%r11), %ymm1, %ymm1
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm0, 8(%r9,%r11)
        vmovupd %ymm1, 40(%r9,%r11)
        add     $64, %r11
        sub     $8, %rcx
        cmp     $8, %rcx
        jge     .Lv8\@

.Lv4chk\@:
        cmp     $4, %rcx
        jl      .Lsc0\@
        /* ---- one ymm (4 doubles) ---- */
        vmovupd 8(%r8,%r11), %ymm0
        vaddpd  (%r8,%r11), %ymm0, %ymm0
        vaddpd  16(%r8,%r11), %ymm0, %ymm0
        vaddpd  8(%rsi,%r11), %ymm0, %ymm0
        vaddpd  8(%rdi,%r11), %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 8(%r9,%r11)
        add     $32, %r11
        sub     $4, %rcx

.Lsc0\@:
        test    %rcx, %rcx
        jz      .Lrowend\@
        /* ---- scalar tail ---- */
.Lsc\@:
        vmovsd  8(%r8,%r11), %xmm0
        vaddsd  (%r8,%r11), %xmm0, %xmm0
        vaddsd  16(%r8,%r11), %xmm0, %xmm0
        vaddsd  8(%rsi,%r11), %xmm0, %xmm0
        vaddsd  8(%rdi,%r11), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 8(%r9,%r11)
        add     $8, %r11
        dec     %rcx
        jnz     .Lsc\@

.Lrowend\@:
        add     %rbp, %r8
        add     %rbp, %r9
        add     %rbp, %rdi
        add     %rbp, %rsi
        dec     %r10
        jnz     .Lrow\@
        .endm

/* ---------------------------------------------------------------- */

        .globl  jacobi2d
        .type   jacobi2d, @function
        .align  16
jacobi2d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r15              /* tsteps */
        mov     %rsi, %r14              /* n      */
        mov     %rdx, %r13              /* A      */
        mov     %rcx, %r12              /* B      */

        cmp     $3, %r14
        jl      .Ldone                  /* nothing interior to do */
        test    %r15, %r15
        jle     .Ldone

        mov     %r14, %rbx
        sub     $2, %rbx                /* m = n-2            */
        mov     %r14, %rbp
        shl     $3, %rbp                /* row stride in bytes */

        vbroadcastsd .Lc_point2(%rip), %ymm15

.Ltloop:
        SWEEP   %r13, %r12              /* A -> B */
        SWEEP   %r12, %r13              /* B -> A */
        dec     %r15
        jnz     .Ltloop

        vzeroupper
.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata.cst8,"aM",@progbits,8
        .align  8
.Lc_point2:
        .quad   0x3fc999999999999a      /* 0.2 */

        .section .note.GNU-stack,"",@progbits
