/* call-id: 042667 */
/* Cholesky factorisation (Cholesky-Banachiewicz, row by row)
 *
 *   long cholesky(long n, double *A)
 *
 *   for i = 0 .. n-1:
 *       for j = 0 .. i-1:
 *           s        = A[i][j] - sum_{k<j} A[i][k]*A[j][k]
 *           A[i][j]  = s / A[j][j]
 *       s = A[i][i] - sum_{k<i} A[i][k]^2
 *       if (!(s > 0)) return i+1
 *       A[i][i] = sqrt(s)
 *   return 0
 *
 * Only the lower triangle (diagonal included) is read and written.
 */

        .text

/* ------------------------------------------------------------------
 * DOT  <len>
 *
 *   xmm0 = sum_{k=0}^{len-1} ((double*)r11)[k] * ((double*)r12)[k]
 *
 *   clobbers: rax, rcx, xmm0-xmm7 (ymm0-ymm7)
 *   reads exactly <len> elements of each row (no over-read)
 * ------------------------------------------------------------------ */
        .macro  DOT len
        vxorpd          %xmm0, %xmm0, %xmm0
        vxorpd          %xmm1, %xmm1, %xmm1
        vxorpd          %xmm2, %xmm2, %xmm2
        vxorpd          %xmm3, %xmm3, %xmm3
        xorl            %eax, %eax              /* k = 0 */
        mov             \len, %rcx
        and             $-16, %rcx              /* 16-element blocks */
        jz              2f
1:      vmovupd         (%r11,%rax,8), %ymm4
        vmovupd         32(%r11,%rax,8), %ymm5
        vmovupd         64(%r11,%rax,8), %ymm6
        vmovupd         96(%r11,%rax,8), %ymm7
        vmulpd          (%r12,%rax,8), %ymm4, %ymm4
        vmulpd          32(%r12,%rax,8), %ymm5, %ymm5
        vmulpd          64(%r12,%rax,8), %ymm6, %ymm6
        vmulpd          96(%r12,%rax,8), %ymm7, %ymm7
        vaddpd          %ymm4, %ymm0, %ymm0
        vaddpd          %ymm5, %ymm1, %ymm1
        vaddpd          %ymm6, %ymm2, %ymm2
        vaddpd          %ymm7, %ymm3, %ymm3
        add             $16, %rax
        cmp             %rcx, %rax
        jb              1b
2:      vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm2, %ymm2
        vaddpd          %ymm2, %ymm0, %ymm0
        mov             \len, %rcx
        and             $-4, %rcx               /* 4-element blocks */
        cmp             %rcx, %rax
        jae             4f
3:      vmovupd         (%r11,%rax,8), %ymm4
        vmulpd          (%r12,%rax,8), %ymm4, %ymm4
        vaddpd          %ymm4, %ymm0, %ymm0
        add             $4, %rax
        cmp             %rcx, %rax
        jb              3b
4:      vextractf128    $1, %ymm0, %xmm1        /* horizontal sum */
        vaddpd          %xmm1, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0
5:      cmp             \len, %rax              /* scalar tail */
        jae             6f
        vmovsd          (%r11,%rax,8), %xmm4
        vmulsd          (%r12,%rax,8), %xmm4, %xmm4
        vaddsd          %xmm4, %xmm0, %xmm0
        inc             %rax
        jmp             5b
6:
        .endm

/* ------------------------------------------------------------------ */

        .globl  cholesky
        .type   cholesky, @function
cholesky:
        push            %rbx
        push            %r12

        mov             %rdi, %r8               /* n                     */
        test            %r8, %r8
        jle             .Lok                    /* nothing to do         */

        mov             %r8, %r9
        shl             $3, %r9                 /* row stride in bytes   */

        xor             %r10d, %r10d            /* i = 0                 */
        mov             %rsi, %r11              /* &A[i][0]              */

.Lrow:
        xor             %ebx, %ebx              /* j = 0                 */
        mov             %rsi, %r12              /* &A[j][0]              */

.Lcol:
        cmp             %r10, %rbx
        jae             .Lcoldone

        DOT             %rbx                    /* xmm0 = sum_{k<j} ...  */

        vmovsd          (%r11,%rbx,8), %xmm1    /* A[i][j]               */
        vsubsd          %xmm0, %xmm1, %xmm1
        vdivsd          (%r12,%rbx,8), %xmm1, %xmm1     /* / A[j][j]     */
        vmovsd          %xmm1, (%r11,%rbx,8)

        add             %r9, %r12
        inc             %rbx
        jmp             .Lcol

.Lcoldone:
        /* here r12 == r11 == &A[i][0] */
        DOT             %r10                    /* sum_{k<i} A[i][k]^2   */

        vmovsd          (%r11,%r10,8), %xmm1    /* A[i][i]               */
        vsubsd          %xmm0, %xmm1, %xmm1
        vxorpd          %xmm2, %xmm2, %xmm2
        vcomisd         %xmm2, %xmm1            /* s  vs  0              */
        jbe             .Lfail                  /* s <= 0 or NaN         */

        vsqrtsd         %xmm1, %xmm1, %xmm1
        vmovsd          %xmm1, (%r11,%r10,8)

        add             %r9, %r11
        inc             %r10
        cmp             %r8, %r10
        jb              .Lrow

.Lok:
        xor             %eax, %eax
        vzeroupper
        pop             %r12
        pop             %rbx
        ret

.Lfail:
        lea             1(%r10), %rax           /* i + 1                 */
        vzeroupper
        pop             %r12
        pop             %rbx
        ret

        .size   cholesky, .-cholesky
        .section        .note.GNU-stack,"",@progbits
