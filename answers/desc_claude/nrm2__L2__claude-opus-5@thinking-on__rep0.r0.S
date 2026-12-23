/* nrm2: double nrm2(long n, const double *x)
 *
 * Returns sqrt( sum_{i=0}^{n-1} x[i]*x[i] )
 *
 * SysV AMD64: n -> %rdi, x -> %rsi, result -> %xmm0
 * Uses SSE2/AVX/AVX2 only (no AVX-512, no FMA required).
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        /* four independent 4-wide accumulators (zeroed, incl. upper lanes) */
        vxorpd          %xmm0, %xmm0, %xmm0
        vxorpd          %xmm1, %xmm1, %xmm1
        vxorpd          %xmm2, %xmm2, %xmm2
        vxorpd          %xmm3, %xmm3, %xmm3

        xorq            %rax, %rax          /* element index            */
        movq            %rdi, %r8           /* remaining element count  */

        cmpq            $16, %r8
        jb              .Lchk8

        .p2align 4
.Lloop16:
        vmovupd         (%rsi,%rax,8),   %ymm4
        vmovupd         32(%rsi,%rax,8), %ymm5
        vmovupd         64(%rsi,%rax,8), %ymm6
        vmovupd         96(%rsi,%rax,8), %ymm7

        vmulpd          %ymm4, %ymm4, %ymm4
        vmulpd          %ymm5, %ymm5, %ymm5
        vmulpd          %ymm6, %ymm6, %ymm6
        vmulpd          %ymm7, %ymm7, %ymm7

        vaddpd          %ymm4, %ymm0, %ymm0
        vaddpd          %ymm5, %ymm1, %ymm1
        vaddpd          %ymm6, %ymm2, %ymm2
        vaddpd          %ymm7, %ymm3, %ymm3

        addq            $16, %rax
        subq            $16, %r8
        cmpq            $16, %r8
        jae             .Lloop16

.Lchk8:
        cmpq            $8, %r8
        jb              .Lchk4

        vmovupd         (%rsi,%rax,8),   %ymm4
        vmovupd         32(%rsi,%rax,8), %ymm5
        vmulpd          %ymm4, %ymm4, %ymm4
        vmulpd          %ymm5, %ymm5, %ymm5
        vaddpd          %ymm4, %ymm0, %ymm0
        vaddpd          %ymm5, %ymm1, %ymm1

        addq            $8, %rax
        subq            $8, %r8

.Lchk4:
        cmpq            $4, %r8
        jb              .Lreduce

        vmovupd         (%rsi,%rax,8), %ymm4
        vmulpd          %ymm4, %ymm4, %ymm4
        vaddpd          %ymm4, %ymm2, %ymm2

        addq            $4, %rax
        subq            $4, %r8

.Lreduce:
        /* horizontal reduction of the four accumulators into %xmm0 low lane */
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm2, %ymm2
        vaddpd          %ymm2, %ymm0, %ymm0

        vextractf128    $1, %ymm0, %xmm1
        vaddpd          %xmm1, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0

        /* scalar tail: 0..3 remaining elements */
        testq           %r8, %r8
        je              .Ldone

        .p2align 4
.Ltail:
        vmovsd          (%rsi,%rax,8), %xmm1
        vmulsd          %xmm1, %xmm1, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0
        addq            $1, %rax
        subq            $1, %r8
        jne             .Ltail

.Ldone:
        vsqrtsd         %xmm0, %xmm0, %xmm0
        vzeroupper
        ret

        .size   nrm2, .-nrm2
        .section        .note.GNU-stack,"",@progbits
