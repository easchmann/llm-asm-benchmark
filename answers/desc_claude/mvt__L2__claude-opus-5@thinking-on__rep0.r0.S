/* call-id: 971119 */
/* void mvt(long n, double *x1, double *x2,
            const double *y_1, const double *y_2, const double *A)

   x1 = x1 + A*y_1
   x2 = x2 + A^T*y_2

   Single fused pass over A:
     for i in [0,n):
        acc = 0
        s   = y_2[i]
        for j in [0,n):
            a       = A[i*n+j]
            acc    += a * y_1[j]
            x2[j]  += a * s
        x1[i] += acc

   Register usage:
     rdi = n
     rsi = x1
     rdx = x2
     rcx = y_1
     r8  = y_2
     r9  = A  (current row pointer)
     rbx = n*8 (row stride in bytes)
     r10 = i
     r11 = j
     rax = loop bound scratch
*/

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        testq   %rdi, %rdi
        jle     .Ldone

        pushq   %rbx
        movq    %rdi, %rbx
        shlq    $3, %rbx                /* row stride in bytes = n*8 */
        xorl    %r10d, %r10d            /* i = 0 */

.Lrow:
        vbroadcastsd (%r8,%r10,8), %ymm3        /* s = y_2[i] in all lanes */
        vxorpd  %ymm0, %ymm0, %ymm0            /* acc0 = 0 */
        vxorpd  %ymm4, %ymm4, %ymm4            /* acc1 = 0 */
        xorl    %r11d, %r11d                   /* j = 0 */

        movq    %rdi, %rax
        andq    $-8, %rax                      /* n & ~7 */
        testq   %rax, %rax
        je      .Lafter8

.Lloop8:
        vmovupd (%r9,%r11,8), %ymm1
        vmovupd 32(%r9,%r11,8), %ymm5
        vmovupd (%rcx,%r11,8), %ymm2
        vmovupd 32(%rcx,%r11,8), %ymm6

        vmulpd  %ymm1, %ymm2, %ymm2            /* A*y1 */
        vmulpd  %ymm5, %ymm6, %ymm6
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm4, %ymm4

        vmulpd  %ymm3, %ymm1, %ymm1            /* A*s */
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  (%rdx,%r11,8), %ymm1, %ymm1
        vaddpd  32(%rdx,%r11,8), %ymm5, %ymm5
        vmovupd %ymm1, (%rdx,%r11,8)
        vmovupd %ymm5, 32(%rdx,%r11,8)

        addq    $8, %r11
        cmpq    %rax, %r11
        jb      .Lloop8

.Lafter8:
        vaddpd  %ymm4, %ymm0, %ymm0

        movq    %rdi, %rax
        andq    $-4, %rax                      /* n & ~3 */
        cmpq    %rax, %r11
        jae     .Lafter4

.Lloop4:
        vmovupd (%r9,%r11,8), %ymm1
        vmovupd (%rcx,%r11,8), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  (%rdx,%r11,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rdx,%r11,8)

        addq    $4, %r11
        cmpq    %rax, %r11
        jb      .Lloop4

.Lafter4:
        /* horizontal sum of ymm0 into xmm0 (scalar) */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        cmpq    %rdi, %r11
        jae     .Lstore

.Lloop1:
        vmovsd  (%r9,%r11,8), %xmm1
        vmovsd  (%rcx,%r11,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  (%rdx,%r11,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx,%r11,8)

        incq    %r11
        cmpq    %rdi, %r11
        jb      .Lloop1

.Lstore:
        vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%r10,8)

        addq    %rbx, %r9                      /* next row of A */
        incq    %r10
        cmpq    %rdi, %r10
        jb      .Lrow

        vzeroupper
        popq    %rbx
.Ldone:
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
