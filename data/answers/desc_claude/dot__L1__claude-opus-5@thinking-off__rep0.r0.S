/* double dot(long n, const double *x, const double *y)
 *   n   -> %rdi
 *   x   -> %rsi
 *   y   -> %rdx
 *   ret -> %xmm0
 *
 * Sequential (in-order) accumulation into a single scalar is NOT required by
 * the spec, but we keep a simple vectorized reduction with 4 partial sums.
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        vxorpd          %xmm0, %xmm0, %xmm0     /* acc0 */
        vxorpd          %xmm1, %xmm1, %xmm1     /* acc1 */
        vxorpd          %xmm2, %xmm2, %xmm2     /* acc2 */
        vxorpd          %xmm3, %xmm3, %xmm3     /* acc3 */

        testq           %rdi, %rdi
        jle             .Ldone_scalar           /* n <= 0 -> return 0.0 */

        xorq            %rax, %rax              /* i = 0 */

        movq            %rdi, %rcx
        andq            $-16, %rcx              /* multiple-of-16 bound */
        jz              .Lafter16

/* ---- main loop: 16 doubles per iteration (4 x ymm) ---- */
.Lloop16:
        vmovupd         (%rsi,%rax,8),   %ymm4
        vmovupd         32(%rsi,%rax,8), %ymm5
        vmovupd         64(%rsi,%rax,8), %ymm6
        vmovupd         96(%rsi,%rax,8), %ymm7

        vmulpd          (%rdx,%rax,8),   %ymm4, %ymm4
        vmulpd          32(%rdx,%rax,8), %ymm5, %ymm5
        vmulpd          64(%rdx,%rax,8), %ymm6, %ymm6
        vmulpd          96(%rdx,%rax,8), %ymm7, %ymm7

        vaddpd          %ymm4, %ymm0, %ymm0
        vaddpd          %ymm5, %ymm1, %ymm1
        vaddpd          %ymm6, %ymm2, %ymm2
        vaddpd          %ymm7, %ymm3, %ymm3

        addq            $16, %rax
        cmpq            %rcx, %rax
        jb              .Lloop16

.Lafter16:
/* ---- 4 doubles per iteration ---- */
        movq            %rdi, %rcx
        andq            $-4, %rcx
        cmpq            %rcx, %rax
        jae             .Lafter4

.Lloop4:
        vmovupd         (%rsi,%rax,8), %ymm4
        vmulpd          (%rdx,%rax,8), %ymm4, %ymm4
        vaddpd          %ymm4, %ymm0, %ymm0
        addq            $4, %rax
        cmpq            %rcx, %rax
        jb              .Lloop4

.Lafter4:
/* ---- combine the four ymm accumulators ---- */
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm2, %ymm2
        vaddpd          %ymm2, %ymm0, %ymm0

        vextractf128    $1, %ymm0, %xmm1
        vaddpd          %xmm1, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0

/* ---- scalar tail (0..3 elements) ---- */
        cmpq            %rdi, %rax
        jae             .Ldone

.Ltail:
        vmovsd          (%rsi,%rax,8), %xmm4
        vmulsd          (%rdx,%rax,8), %xmm4, %xmm4
        vaddsd          %xmm4, %xmm0, %xmm0
        addq            $1, %rax
        cmpq            %rdi, %rax
        jb              .Ltail

.Ldone:
        vzeroupper
        ret

.Ldone_scalar:
        vzeroupper
        ret

        .size   dot, .-dot
        .section        .note.GNU-stack,"",@progbits
