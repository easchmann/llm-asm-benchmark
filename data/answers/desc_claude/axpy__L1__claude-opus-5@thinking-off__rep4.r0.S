/* call-id: 711268 */
/* void axpy(long n, double a, const double *x, double *y)
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 *   rdx = y
 */

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        testq   %rdi, %rdi
        jle     .Ldone

        /* broadcast a into ymm1 (low 128 also used for SSE path) */
        vmovddup %xmm0, %xmm1              /* xmm1 = [a, a] */
        vinsertf128 $1, %xmm1, %ymm1, %ymm1 /* ymm1 = [a,a,a,a] */

        xorq    %rax, %rax                 /* i = 0 */

        movq    %rdi, %rcx
        andq    $-16, %rcx                 /* count of elements in 16-wide blocks */
        jz      .Ltail8

.Lloop16:
        vmovupd (%rsi,%rax,8), %ymm2
        vmovupd 32(%rsi,%rax,8), %ymm3
        vmovupd 64(%rsi,%rax,8), %ymm4
        vmovupd 96(%rsi,%rax,8), %ymm5

        vmovupd (%rdx,%rax,8), %ymm6
        vmovupd 32(%rdx,%rax,8), %ymm7
        vmovupd 64(%rdx,%rax,8), %ymm8
        vmovupd 96(%rdx,%rax,8), %ymm9

        vfmadd132pd %ymm1, %ymm6, %ymm2
        vfmadd132pd %ymm1, %ymm7, %ymm3
        vfmadd132pd %ymm1, %ymm8, %ymm4
        vfmadd132pd %ymm1, %ymm9, %ymm5

        vmovupd %ymm2, (%rdx,%rax,8)
        vmovupd %ymm3, 32(%rdx,%rax,8)
        vmovupd %ymm4, 64(%rdx,%rax,8)
        vmovupd %ymm5, 96(%rdx,%rax,8)

        addq    $16, %rax
        cmpq    %rcx, %rax
        jb      .Lloop16

.Ltail8:
        movq    %rdi, %rcx
        subq    %rax, %rcx
        cmpq    $8, %rcx
        jb      .Ltail4

        vmovupd (%rsi,%rax,8), %ymm2
        vmovupd 32(%rsi,%rax,8), %ymm3
        vmovupd (%rdx,%rax,8), %ymm6
        vmovupd 32(%rdx,%rax,8), %ymm7
        vfmadd132pd %ymm1, %ymm6, %ymm2
        vfmadd132pd %ymm1, %ymm7, %ymm3
        vmovupd %ymm2, (%rdx,%rax,8)
        vmovupd %ymm3, 32(%rdx,%rax,8)
        addq    $8, %rax

.Ltail4:
        movq    %rdi, %rcx
        subq    %rax, %rcx
        cmpq    $4, %rcx
        jb      .Ltail2

        vmovupd (%rsi,%rax,8), %ymm2
        vmovupd (%rdx,%rax,8), %ymm6
        vfmadd132pd %ymm1, %ymm6, %ymm2
        vmovupd %ymm2, (%rdx,%rax,8)
        addq    $4, %rax

.Ltail2:
        movq    %rdi, %rcx
        subq    %rax, %rcx
        cmpq    $2, %rcx
        jb      .Ltail1

        vmovupd (%rsi,%rax,8), %xmm2
        vmovupd (%rdx,%rax,8), %xmm6
        vfmadd132pd %xmm1, %xmm6, %xmm2
        vmovupd %xmm2, (%rdx,%rax,8)
        addq    $2, %rax

.Ltail1:
        cmpq    %rdi, %rax
        jae     .Lend

        vmovsd  (%rsi,%rax,8), %xmm2
        vmovsd  (%rdx,%rax,8), %xmm6
        vfmadd132sd %xmm1, %xmm6, %xmm2
        vmovsd  %xmm2, (%rdx,%rax,8)

.Lend:
        vzeroupper
.Ldone:
        ret
        .size   axpy, .-axpy
        .section .note.GNU-stack,"",@progbits
