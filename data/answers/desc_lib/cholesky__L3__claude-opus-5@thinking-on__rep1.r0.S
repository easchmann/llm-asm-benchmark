/* Cholesky factorisation: long cholesky(long n, double *A)
 *
 *   for i = 0 .. n-1
 *     for j = 0 .. i
 *       s = A[i*n+j] - sum_{k<j} A[i*n+k]*A[j*n+k]
 *       if j < i:  A[i*n+j] = s / A[j*n+j]
 *       else:      if !(s > 0) return i+1 ; A[i*n+i] = sqrt(s)
 *   return 0
 *
 * Only the lower triangle is read/written; the strict upper triangle is
 * left untouched.  The inner dot product is vectorised with AVX
 * (8 doubles / iteration, two accumulators), no FMA, no AVX-512.
 */

        .text
        .globl  cholesky
        .type   cholesky, @function

cholesky:
        push    %rbx
        push    %r12

        mov     %rdi, %r8               /* n                        */
        lea     0(,%rdi,8), %r9         /* row stride in bytes      */
        xor     %ecx, %ecx              /* i = 0                    */
        mov     %rsi, %r10              /* rowi = A + i*n           */
        test    %r8, %r8
        jle     .Lok                    /* n <= 0 -> nothing to do  */

.Lrow:
        xor     %edx, %edx              /* j = 0                    */
        mov     %rsi, %r11              /* rowj = A + j*n           */

.Lcol:
        /* ---- dot product of rowi[0..j-1] and rowj[0..j-1] ---- */
        vxorpd  %xmm0, %xmm0, %xmm0     /* acc0 (also clears ymm0)  */
        vxorpd  %xmm3, %xmm3, %xmm3     /* acc1 (also clears ymm3)  */
        xor     %ebx, %ebx              /* k = 0                    */

        mov     %rdx, %r12
        and     $-8, %r12               /* j rounded down to mult. 8 */
        je      .Lv4

.Lv8:
        vmovupd (%r10,%rbx,8), %ymm1
        vmovupd 32(%r10,%rbx,8), %ymm2
        vmulpd  (%r11,%rbx,8), %ymm1, %ymm1
        vmulpd  32(%r11,%rbx,8), %ymm2, %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm3, %ymm3
        add     $8, %rbx
        cmp     %r12, %rbx
        jb      .Lv8

.Lv4:
        vaddpd  %ymm3, %ymm0, %ymm0
        mov     %rdx, %r12
        and     $-4, %r12               /* j rounded down to mult. 4 */
        cmp     %r12, %rbx
        jae     .Lhsum
        vmovupd (%r10,%rbx,8), %ymm1
        vmulpd  (%r11,%rbx,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $4, %rbx

.Lhsum:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* scalar accumulator       */

.Ltail:
        cmp     %rdx, %rbx
        jae     .Ldotdone
        vmovsd  (%r10,%rbx,8), %xmm1
        vmulsd  (%r11,%rbx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %rbx
        jmp     .Ltail

.Ldotdone:
        vmovsd  (%r10,%rdx,8), %xmm2    /* A[i*n+j]                 */
        vsubsd  %xmm0, %xmm2, %xmm2     /* s                        */

        cmp     %rcx, %rdx
        je      .Ldiag

        /* ---- off-diagonal: L[i][j] = s / L[j][j] ---- */
        vdivsd  (%r11,%rdx,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%rdx,8)
        add     %r9, %r11               /* rowj += n                */
        inc     %rdx
        jmp     .Lcol

.Ldiag:
        /* ---- diagonal: need s > 0 (NaN also fails) ---- */
        vxorpd  %xmm1, %xmm1, %xmm1
        vcomisd %xmm1, %xmm2            /* compare s with 0.0       */
        jbe     .Lfail                  /* s <= 0 or unordered      */
        vsqrtsd %xmm2, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%rdx,8)

        add     %r9, %r10               /* rowi += n                */
        inc     %rcx
        cmp     %r8, %rcx
        jb      .Lrow

.Lok:
        xor     %eax, %eax
        jmp     .Lret

.Lfail:
        lea     1(%rcx), %rax           /* i + 1                    */

.Lret:
        vzeroupper
        pop     %r12
        pop     %rbx
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
