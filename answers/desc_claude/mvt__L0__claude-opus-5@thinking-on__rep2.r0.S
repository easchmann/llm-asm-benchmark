/* call-id: 464578 */
/* void mvt(long n, double *x1, double *x2,
            const double *y_1, const double *y_2, const double *A)

   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

   The two original loop nests are independent (loop 1 writes x1, loop 2
   writes x2, and no arrays overlap).  Loop 2 is interchanged so that it
   traverses A row-wise as well:

       for (j = 0; j < n; j++)
           for (i = 0; i < n; i++)
               x2[i] += A[j*n+i] * y_2[j];

   Both nests are then fused into a single pass over the rows of A:

       for (i = 0; i < n; i++) {
           s = y_2[i];
           acc = 0;
           for (j = 0; j < n; j++) {
               a = A[i*n+j];
               acc    += a * y_1[j];
               x2[j]  += a * s;
           }
           x1[i] += acc;
       }
*/

        .text
        .globl  mvt
        .type   mvt, @function
        .align  16
mvt:
        test    %rdi, %rdi
        jle     .Lret

        push    %rbx

        mov     %r9, %r11               /* r11 = pointer to current row of A */
        xor     %r10, %r10              /* i = 0                             */

        mov     %rdi, %rbx
        and     $-8, %rbx               /* n & ~7  : limit for 8-wide body   */
        mov     %rdi, %r9
        and     $-4, %r9                /* n & ~3  : limit for 4-wide body   */

        .align  16
.Louter:
        vxorpd          %ymm0, %ymm0, %ymm0     /* acc0 */
        vxorpd          %ymm5, %ymm5, %ymm5     /* acc1 */
        vbroadcastsd    (%r8,%r10,8), %ymm3     /* s = y_2[i] broadcast */
        xor             %rax, %rax              /* j = 0 */

        cmp     %rbx, %rax
        jge     .L4test

        .align  16
.L8:
        vmovupd (%r11,%rax,8), %ymm1
        vmovupd 32(%r11,%rax,8), %ymm4

        vmulpd  (%rcx,%rax,8), %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmulpd  32(%rcx,%rax,8), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5

        vmulpd  %ymm3, %ymm1, %ymm2
        vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%rdx,%rax,8)

        vmulpd  %ymm3, %ymm4, %ymm6
        vaddpd  32(%rdx,%rax,8), %ymm6, %ymm6
        vmovupd %ymm6, 32(%rdx,%rax,8)

        add     $8, %rax
        cmp     %rbx, %rax
        jl      .L8

.L4test:
        cmp     %r9, %rax
        jge     .Lreduce

        .align  16
.L4:
        vmovupd (%r11,%rax,8), %ymm1
        vmulpd  (%rcx,%rax,8), %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vmulpd  %ymm3, %ymm1, %ymm2
        vaddpd  (%rdx,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%rdx,%rax,8)

        add     $4, %rax
        cmp     %r9, %rax
        jl      .L4

.Lreduce:
        vaddpd          %ymm5, %ymm0, %ymm0
        vextractf128    $1, %ymm0, %xmm1
        vaddpd          %xmm1, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0

        cmp     %rdi, %rax
        jge     .Lstore

        .align  16
.L1:
        vmovsd  (%r11,%rax,8), %xmm1
        vmulsd  (%rcx,%rax,8), %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        vmulsd  %xmm3, %xmm1, %xmm2
        vaddsd  (%rdx,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx,%rax,8)

        add     $1, %rax
        cmp     %rdi, %rax
        jl      .L1

.Lstore:
        vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%r10,8)

        lea     (%r11,%rdi,8), %r11     /* next row of A */
        add     $1, %r10
        cmp     %rdi, %r10
        jl      .Louter

        vzeroupper
        pop     %rbx
.Lret:
        ret

        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
