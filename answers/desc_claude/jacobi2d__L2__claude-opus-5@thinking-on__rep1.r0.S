/* jacobi2d: 5-point Jacobi stencil, AVX implementation
 *
 *   void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

        .section .rodata
        .align 8
.LC_02:
        .double 0.2

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

/* ---------------------------------------------------------------------
 * SWEEP src, dst, tag
 *
 *   for i = 1 .. n-2
 *     for j = 1 .. n-2
 *       dst[i][j] = 0.2*(src[i][j] + src[i][j-1] + src[i][j+1]
 *                        + src[i+1][j] + src[i-1][j])
 *
 * Uses: rbx = &src[i][1], r15 = &src[i-1][1], rbp = &src[i+1][1],
 *       r12 = &dst[i][1], r10 = row counter, rax = byte offset
 * Needs: r8  = n*8               (row stride in bytes)
 *        r9  = n-2               (interior elements per row)
 *        r13 = (n-2)*8           (interior bytes per row)
 *        r14 = ((n-2) & ~3)*8    (bytes covered by 4-wide loop)
 *        rsi = ((n-2) & ~7)*8    (bytes covered by 8-wide loop)
 *        ymm15 = { 0.2, 0.2, 0.2, 0.2 }
 * --------------------------------------------------------------------- */
        .macro  SWEEP src, dst, tag
        mov     \src, %rbx
        add     %r8, %rbx               /* row 1            */
        add     $8, %rbx                /* column 1         */
        mov     %rbx, %r15
        sub     %r8, %r15               /* row i-1, col 1   */
        mov     %rbx, %rbp
        add     %r8, %rbp               /* row i+1, col 1   */
        mov     \dst, %r12
        add     %r8, %r12
        add     $8, %r12
        mov     %r9, %r10               /* number of interior rows */

.Lrow\tag:
        xor     %eax, %eax

        cmp     %rsi, %rax
        jge     .L4chk\tag
        .align  16
.Lv8\tag:
        vmovupd (%rbx,%rax), %ymm0
        vmovupd 32(%rbx,%rax), %ymm1
        vaddpd  -8(%rbx,%rax), %ymm0, %ymm0
        vaddpd  24(%rbx,%rax), %ymm1, %ymm1
        vaddpd  8(%rbx,%rax), %ymm0, %ymm0
        vaddpd  40(%rbx,%rax), %ymm1, %ymm1
        vaddpd  (%rbp,%rax), %ymm0, %ymm0
        vaddpd  32(%rbp,%rax), %ymm1, %ymm1
        vaddpd  (%r15,%rax), %ymm0, %ymm0
        vaddpd  32(%r15,%rax), %ymm1, %ymm1
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm0, (%r12,%rax)
        vmovupd %ymm1, 32(%r12,%rax)
        add     $64, %rax
        cmp     %rsi, %rax
        jl      .Lv8\tag

.L4chk\tag:
        cmp     %r14, %rax
        jge     .Lsc\tag
        .align  16
.Lv4\tag:
        vmovupd (%rbx,%rax), %ymm0
        vaddpd  -8(%rbx,%rax), %ymm0, %ymm0
        vaddpd  8(%rbx,%rax), %ymm0, %ymm0
        vaddpd  (%rbp,%rax), %ymm0, %ymm0
        vaddpd  (%r15,%rax), %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%rax)
        add     $32, %rax
        cmp     %r14, %rax
        jl      .Lv4\tag

.Lsc\tag:
        cmp     %r13, %rax
        jge     .Lrowend\tag
.Ls1\tag:
        vmovsd  (%rbx,%rax), %xmm0
        vaddsd  -8(%rbx,%rax), %xmm0, %xmm0
        vaddsd  8(%rbx,%rax), %xmm0, %xmm0
        vaddsd  (%rbp,%rax), %xmm0, %xmm0
        vaddsd  (%r15,%rax), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%rax)
        add     $8, %rax
        cmp     %r13, %rax
        jl      .Ls1\tag

.Lrowend\tag:
        add     %r8, %rbx
        add     %r8, %r15
        add     %r8, %rbp
        add     %r8, %r12
        dec     %r10
        jnz     .Lrow\tag
        .endm

/* --------------------------------------------------------------------- */

jacobi2d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        test    %rdi, %rdi
        jle     .Ldone

        mov     %rsi, %r8
        shl     $3, %r8                 /* n*8 : row stride in bytes */

        lea     -2(%rsi), %r9           /* m = n-2  (>= 1)           */

        mov     %r9, %r13
        shl     $3, %r13                /* m*8                       */

        mov     %r9, %r14
        and     $-4, %r14
        shl     $3, %r14                /* (m & ~3)*8                */

        mov     %r9, %rsi               /* n no longer needed        */
        and     $-8, %rsi
        shl     $3, %rsi                /* (m & ~7)*8                */

        vbroadcastsd .LC_02(%rip), %ymm15

        .align  16
.Ltloop:
        SWEEP   %rdx, %rcx, a2b         /* B <- stencil(A) */
        SWEEP   %rcx, %rdx, b2a         /* A <- stencil(B) */
        dec     %rdi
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
        .section .note.GNU-stack,"",@progbits
