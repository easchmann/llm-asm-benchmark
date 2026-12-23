/* Cholesky factorization: A = L*L^T  (lower triangular, in place)
 *
 *   long cholesky(long n, double *A)
 *
 * row-major, element (i,j) at A[i*n+j].
 * Returns 0 on success, k+1 if the leading (k+1)x(k+1) block is not SPD.
 *
 * x86-64 System V, AT&T syntax, SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 */

        .text

/* ------------------------------------------------------------------ *
 * DOT1 :  xmm0 = sum_{k=0}^{rbx-1}  r10[k] * r11[k]
 *         clobbers rcx, rdx, ymm0..ymm7
 * ------------------------------------------------------------------ */
        .macro DOT1
        vxorpd          %xmm0, %xmm0, %xmm0
        vxorpd          %xmm1, %xmm1, %xmm1
        xorl            %ecx, %ecx
        movq            %rbx, %rdx
        andq            $-8, %rdx
        jz              2f
        .p2align 4
1:
        vmovupd         (%r10,%rcx,8), %ymm4
        vmovupd         32(%r10,%rcx,8), %ymm5
        vmovupd         (%r11,%rcx,8), %ymm6
        vmovupd         32(%r11,%rcx,8), %ymm7
        vmulpd          %ymm4, %ymm6, %ymm6
        vmulpd          %ymm5, %ymm7, %ymm7
        vaddpd          %ymm6, %ymm0, %ymm0
        vaddpd          %ymm7, %ymm1, %ymm1
        addq            $8, %rcx
        cmpq            %rdx, %rcx
        jb              1b
2:
        vaddpd          %ymm1, %ymm0, %ymm0
        movq            %rbx, %rdx
        andq            $-4, %rdx
        cmpq            %rdx, %rcx
        jae             4f
        .p2align 4
3:
        vmovupd         (%r10,%rcx,8), %ymm4
        vmovupd         (%r11,%rcx,8), %ymm6
        vmulpd          %ymm4, %ymm6, %ymm6
        vaddpd          %ymm6, %ymm0, %ymm0
        addq            $4, %rcx
        cmpq            %rdx, %rcx
        jb              3b
4:
        vextractf128    $1, %ymm0, %xmm4
        vaddpd          %xmm4, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm4
        vaddsd          %xmm4, %xmm0, %xmm0
        cmpq            %rbx, %rcx
        jae             6f
        .p2align 4
5:
        vmovsd          (%r10,%rcx,8), %xmm4
        vmovsd          (%r11,%rcx,8), %xmm6
        vmulsd          %xmm4, %xmm6, %xmm6
        vaddsd          %xmm6, %xmm0, %xmm0
        incq            %rcx
        cmpq            %rbx, %rcx
        jb              5b
6:
        .endm

/* ------------------------------------------------------------------ *
 * DOT2 :  xmm0 = sum r10[k]*r11[k] , xmm1 = sum r10[k]*r13[k]
 *         clobbers rcx, rdx, ymm0..ymm7
 * ------------------------------------------------------------------ */
        .macro DOT2
        vxorpd          %xmm0, %xmm0, %xmm0
        vxorpd          %xmm1, %xmm1, %xmm1
        vxorpd          %xmm2, %xmm2, %xmm2
        vxorpd          %xmm3, %xmm3, %xmm3
        xorl            %ecx, %ecx
        movq            %rbx, %rdx
        andq            $-8, %rdx
        jz              2f
        .p2align 4
1:
        vmovupd         (%r10,%rcx,8), %ymm4
        vmovupd         32(%r10,%rcx,8), %ymm5
        vmovupd         (%r11,%rcx,8), %ymm6
        vmulpd          %ymm4, %ymm6, %ymm6
        vaddpd          %ymm6, %ymm0, %ymm0
        vmovupd         32(%r11,%rcx,8), %ymm7
        vmulpd          %ymm5, %ymm7, %ymm7
        vaddpd          %ymm7, %ymm1, %ymm1
        vmovupd         (%r13,%rcx,8), %ymm6
        vmulpd          %ymm4, %ymm6, %ymm6
        vaddpd          %ymm6, %ymm2, %ymm2
        vmovupd         32(%r13,%rcx,8), %ymm7
        vmulpd          %ymm5, %ymm7, %ymm7
        vaddpd          %ymm7, %ymm3, %ymm3
        addq            $8, %rcx
        cmpq            %rdx, %rcx
        jb              1b
2:
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm2, %ymm2
        movq            %rbx, %rdx
        andq            $-4, %rdx
        cmpq            %rdx, %rcx
        jae             4f
        .p2align 4
3:
        vmovupd         (%r10,%rcx,8), %ymm4
        vmovupd         (%r11,%rcx,8), %ymm6
        vmulpd          %ymm4, %ymm6, %ymm6
        vaddpd          %ymm6, %ymm0, %ymm0
        vmovupd         (%r13,%rcx,8), %ymm7
        vmulpd          %ymm4, %ymm7, %ymm7
        vaddpd          %ymm7, %ymm2, %ymm2
        addq            $4, %rcx
        cmpq            %rdx, %rcx
        jb              3b
4:
        vextractf128    $1, %ymm0, %xmm4
        vaddpd          %xmm4, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm4
        vaddsd          %xmm4, %xmm0, %xmm0
        vextractf128    $1, %ymm2, %xmm5
        vaddpd          %xmm5, %xmm2, %xmm2
        vunpckhpd       %xmm2, %xmm2, %xmm5
        vaddsd          %xmm5, %xmm2, %xmm2
        vmovapd         %xmm2, %xmm1
        cmpq            %rbx, %rcx
        jae             6f
        .p2align 4
5:
        vmovsd          (%r10,%rcx,8), %xmm4
        vmovsd          (%r11,%rcx,8), %xmm6
        vmulsd          %xmm4, %xmm6, %xmm6
        vaddsd          %xmm6, %xmm0, %xmm0
        vmovsd          (%r13,%rcx,8), %xmm7
        vmulsd          %xmm4, %xmm7, %xmm7
        vaddsd          %xmm7, %xmm1, %xmm1
        incq            %rcx
        cmpq            %rbx, %rcx
        jb              5b
6:
        .endm

/* ------------------------------------------------------------------ */
        .globl  cholesky
        .type   cholesky, @function
        .p2align 4
cholesky:
        pushq           %rbx
        pushq           %r12
        pushq           %r13

        movq            %rdi, %r8               /* n                    */
        xorl            %eax, %eax
        testq           %r8, %r8
        jle             .Lret                   /* n <= 0 : nothing      */

        leaq            0(,%r8,8), %r9          /* stride in bytes       */
        xorl            %ebx, %ebx              /* j = 0                 */
        movq            %rsi, %r10              /* row j = A             */

        .p2align 4
.Louter:
        /* ---- diagonal element: s = A[j][j] - sum_{k<j} A[j][k]^2 ---- */
        movq            %r10, %r11
        DOT1
        vmovsd          (%r11,%rbx,8), %xmm1
        vsubsd          %xmm0, %xmm1, %xmm0

        vxorpd          %xmm2, %xmm2, %xmm2
        vucomisd        %xmm2, %xmm0            /* s vs 0 (NaN -> jbe)   */
        jbe             .Lfail

        vsqrtsd         %xmm0, %xmm0, %xmm8     /* d = sqrt(s)           */
        vmovsd          %xmm8, (%r11,%rbx,8)

        /* ---- column below the diagonal, two rows at a time ---------- */
        leaq            (%r10,%r9), %r11        /* row i, i = j+1        */
        leaq            1(%rbx), %r12           /* i                     */

        .p2align 4
.Lpair:
        leaq            2(%r12), %rax
        cmpq            %r8, %rax
        jg              .Ltail1                 /* need i+2 <= n         */

        leaq            (%r11,%r9), %r13        /* row i+1               */
        DOT2
        vmovsd          (%r11,%rbx,8), %xmm4
        vsubsd          %xmm0, %xmm4, %xmm4
        vdivsd          %xmm8, %xmm4, %xmm4
        vmovsd          %xmm4, (%r11,%rbx,8)
        vmovsd          (%r13,%rbx,8), %xmm5
        vsubsd          %xmm1, %xmm5, %xmm5
        vdivsd          %xmm8, %xmm5, %xmm5
        vmovsd          %xmm5, (%r13,%rbx,8)

        leaq            (%r13,%r9), %r11
        addq            $2, %r12
        jmp             .Lpair

.Ltail1:
        cmpq            %r8, %r12
        jge             .Lnextj
        DOT1
        vmovsd          (%r11,%rbx,8), %xmm4
        vsubsd          %xmm0, %xmm4, %xmm4
        vdivsd          %xmm8, %xmm4, %xmm4
        vmovsd          %xmm4, (%r11,%rbx,8)

.Lnextj:
        addq            %r9, %r10               /* next row              */
        incq            %rbx
        cmpq            %r8, %rbx
        jl              .Louter

        xorl            %eax, %eax
        jmp             .Lret

.Lfail:
        leaq            1(%rbx), %rax

.Lret:
        vzeroupper
        popq            %r13
        popq            %r12
        popq            %rbx
        ret
        .size   cholesky, .-cholesky
        .section        .note.GNU-stack,"",@progbits
