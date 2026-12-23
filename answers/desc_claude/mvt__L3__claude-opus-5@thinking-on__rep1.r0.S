/* call-id: 931807 */
/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 *   for (i = 0; i < n; i++)
 *       for (j = 0; j < n; j++)
 *           x1[i] += A[i*n + j] * y_1[j];
 *   for (i = 0; i < n; i++)
 *       for (j = 0; j < n; j++)
 *           x2[i] += A[j*n + i] * y_2[j];
 *
 * Register usage:
 *   rdi = n          rsi = x1      rdx = x2
 *   rcx = y_1        r8  = y_2     r9  = A
 *   rbx = n*8 (row stride in bytes)
 *   r12 = n-7        r13 = n-3     r14 = outer counter
 *   r10 = current row pointer of A
 *   rax = inner index
 */

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14

        test    %rdi, %rdi
        jle     .Ldone

        mov     %rdi, %rbx
        shl     $3, %rbx                /* row stride in bytes */
        lea     -7(%rdi), %r12          /* limit for 8-wide loop */
        lea     -3(%rdi), %r13          /* limit for 4-wide step */

/* ------------------------------------------------------------------ */
/* Part 1:  x1[i] += sum_j A[i][j] * y_1[j]                            */
/* ------------------------------------------------------------------ */
        xor     %r14, %r14              /* i = 0 */
        mov     %r9, %r10               /* row pointer = A */

.L1i:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xor     %rax, %rax              /* j = 0 */

        cmp     %r12, %rax
        jge     .L1t4
.L1j8:
        vmovupd (%r10,%rax,8), %ymm2
        vmovupd 32(%r10,%rax,8), %ymm3
        vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
        vmulpd  32(%rcx,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        add     $8, %rax
        cmp     %r12, %rax
        jl      .L1j8

.L1t4:
        vaddpd  %ymm1, %ymm0, %ymm0
        cmp     %r13, %rax
        jge     .L1red
        vmovupd (%r10,%rax,8), %ymm2
        vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        add     $4, %rax

.L1red:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.L1s:
        cmp     %rdi, %rax
        jge     .L1store
        vmovsd  (%r10,%rax,8), %xmm2
        vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        inc     %rax
        jmp     .L1s

.L1store:
        vaddsd  (%rsi,%r14,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%r14,8)

        add     %rbx, %r10              /* next row of A */
        inc     %r14
        cmp     %rdi, %r14
        jl      .L1i

/* ------------------------------------------------------------------ */
/* Part 2:  x2[i] += sum_j A[j][i] * y_2[j]                            */
/*          (row-wise AXPY:  for each row j, x2 += A[j][:] * y_2[j])   */
/* ------------------------------------------------------------------ */
        xor     %r14, %r14              /* j = 0 */
        mov     %r9, %r10               /* row pointer = A */

.L2j:
        vbroadcastsd (%r8,%r14,8), %ymm4
        xor     %rax, %rax              /* i = 0 */

        cmp     %r12, %rax
        jge     .L2t4
.L2i8:
        vmovupd (%r10,%rax,8), %ymm0
        vmovupd 32(%r10,%rax,8), %ymm1
        vmulpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm1, %ymm1
        vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
        vaddpd  32(%rdx,%rax,8), %ymm1, %ymm1
        vmovupd %ymm0, (%rdx,%rax,8)
        vmovupd %ymm1, 32(%rdx,%rax,8)
        add     $8, %rax
        cmp     %r12, %rax
        jl      .L2i8

.L2t4:
        cmp     %r13, %rax
        jge     .L2t1
        vmovupd (%r10,%rax,8), %ymm0
        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rdx,%rax,8)
        add     $4, %rax

.L2t1:
        cmp     %rdi, %rax
        jge     .L2next
        vmovsd  (%r10,%rax,8), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%rax,8)
        inc     %rax
        jmp     .L2t1

.L2next:
        add     %rbx, %r10              /* next row of A */
        inc     %r14
        cmp     %rdi, %r14
        jl      .L2j

.Ldone:
        vzeroupper
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
