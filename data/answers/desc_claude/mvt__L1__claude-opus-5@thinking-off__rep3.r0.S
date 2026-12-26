/* mvt: x1[i] += sum_j A[i][j]*y_1[j] ;  x2[i] += sum_j A[j][i]*y_2[j]
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Loops are fused into a single pass over A:
 *   for i: s = 0; a = y_2[i]
 *          for j: s += A[i][j]*y_1[j];  x2[j] += a*A[i][j]
 *          x1[i] += s
 */

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        testq   %rdi, %rdi
        jle     .Lret

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13

        movq    %rdi, %r11              /* n                        */
        movq    %r9,  %r10              /* A row pointer            */
        xorl    %ebx, %ebx              /* i = 0                    */

        /* byte length of a row */
        movq    %r11, %r13
        shlq    $3,   %r13              /* n*8                      */

        /* number of j handled by the 4-wide vector body: n & ~3 */
        movq    %r11, %r12
        andq    $-4,  %r12              /* vector trip count (elems)*/

        vzeroupper

.Lrow:
        /* broadcast y_2[i] */
        vbroadcastsd    (%r8,%rbx,8), %ymm3     /* a = y_2[i]       */

        vxorpd  %xmm0, %xmm0, %xmm0     /* acc0 (ymm0)              */
        vxorpd  %xmm1, %xmm1, %xmm1     /* acc1 (ymm1)              */

        xorl    %eax, %eax              /* j = 0                    */

        /* ---- main vector loop, 8 doubles per iteration ---- */
        movq    %r12, %rbp
        andq    $-8,  %rbp              /* 8-wide trip count        */
        cmpq    $0,   %rbp
        je      .Lv4

.Lv8:
        vmovupd (%r10,%rax,8),   %ymm4          /* A[i][j..j+3]     */
        vmovupd 32(%r10,%rax,8), %ymm5          /* A[i][j+4..j+7]   */

        vmovupd (%rcx,%rax,8),   %ymm6          /* y_1[j..]         */
        vmovupd 32(%rcx,%rax,8), %ymm7

        vmulpd  %ymm6, %ymm4, %ymm6
        vmulpd  %ymm7, %ymm5, %ymm7
        vaddpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm7, %ymm1, %ymm1

        vmovupd (%rdx,%rax,8),   %ymm6          /* x2[j..]          */
        vmovupd 32(%rdx,%rax,8), %ymm7
        vmulpd  %ymm3, %ymm4, %ymm4             /* a*A              */
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm7, %ymm7
        vmovupd %ymm6, (%rdx,%rax,8)
        vmovupd %ymm7, 32(%rdx,%rax,8)

        addq    $8,   %rax
        cmpq    %rbp, %rax
        jb      .Lv8

.Lv4:
        /* ---- one optional 4-wide iteration ---- */
        cmpq    %r12, %rax
        jae     .Lvdone

        vmovupd (%r10,%rax,8), %ymm4
        vmovupd (%rcx,%rax,8), %ymm6
        vmulpd  %ymm6, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0

        vmovupd (%rdx,%rax,8), %ymm7
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm7, %ymm7
        vmovupd %ymm7, (%rdx,%rax,8)

        addq    $4, %rax

.Lvdone:
        /* horizontal reduce ymm0+ymm1 -> xmm0 (scalar) */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128    $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* ---- scalar tail over remaining j ---- */
        cmpq    %r11, %rax
        jae     .Lrowend

.Ltail:
        vmovsd  (%r10,%rax,8), %xmm4            /* A[i][j]          */
        vmovsd  (%rcx,%rax,8), %xmm5            /* y_1[j]           */
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0

        vmovsd  (%rdx,%rax,8), %xmm6            /* x2[j]            */
        vmulsd  %xmm3, %xmm4, %xmm4             /* a*A[i][j]        */
        vaddsd  %xmm4, %xmm6, %xmm6
        vmovsd  %xmm6, (%rdx,%rax,8)

        incq    %rax
        cmpq    %r11, %rax
        jb      .Ltail

.Lrowend:
        /* x1[i] += s */
        vaddsd  (%rsi,%rbx,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%rbx,8)

        addq    %r13, %r10              /* next row of A            */
        incq    %rbx
        cmpq    %r11, %rbx
        jb      .Lrow

        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
.Lret:
        ret
        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
