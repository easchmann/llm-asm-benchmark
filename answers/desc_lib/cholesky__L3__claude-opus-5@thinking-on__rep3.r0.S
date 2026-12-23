/* call-id: 267813 */
/* long cholesky(long n, double *A) — AVX/AVX2, no FMA, no AVX-512 */

        .text
        .globl  cholesky
        .type   cholesky, @function
cholesky:
        push    %r12
        push    %r13

        mov     %rdi, %r11          /* r11 = n*8  = row stride in bytes      */
        shl     $3, %r11

        xor     %r8d, %r8d          /* i = 0                                 */
        mov     %rsi, %r12          /* r12 = &A[i*n]                         */

.Lrow:
        xor     %r9d, %r9d          /* j = 0                                 */
        mov     %rsi, %r13          /* r13 = &A[j*n]                         */

.Lcol:
        vmovsd  (%r12,%r9,8), %xmm0 /* s = A[i*n+j]                          */

        /* ---- dot = sum_{k=0}^{j-1} A[i*n+k] * A[j*n+k] ------------------ */
        vxorpd  %xmm4, %xmm4, %xmm4 /* zeroes full ymm4                      */
        vxorpd  %xmm5, %xmm5, %xmm5
        xor     %ecx, %ecx          /* k = 0                                 */
        mov     %r9, %rdx           /* remaining = j                         */
        sub     $8, %rdx
        jb      .Ltail4

.Lk8:
        vmovupd (%r12,%rcx,8), %ymm6
        vmovupd 32(%r12,%rcx,8), %ymm7
        vmulpd  (%r13,%rcx,8), %ymm6, %ymm6
        vmulpd  32(%r13,%rcx,8), %ymm7, %ymm7
        vaddpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm5, %ymm5
        add     $8, %rcx
        sub     $8, %rdx
        jae     .Lk8

.Ltail4:
        add     $8, %rdx            /* 0..7 elements left                    */
        vaddpd  %ymm5, %ymm4, %ymm4
        cmp     $4, %rdx
        jb      .Lhsum
        vmovupd (%r12,%rcx,8), %ymm6
        vmulpd  (%r13,%rcx,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        add     $4, %rcx
        sub     $4, %rdx

.Lhsum:
        vextractf128 $1, %ymm4, %xmm1
        vaddpd  %xmm1, %xmm4, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1 /* xmm1 = partial dot                    */

        test    %rdx, %rdx
        jz      .Ldot_done
.Lk1:
        vmovsd  (%r12,%rcx,8), %xmm6
        vmulsd  (%r13,%rcx,8), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm1, %xmm1
        add     $1, %rcx
        sub     $1, %rdx
        jnz     .Lk1

.Ldot_done:
        vsubsd  %xmm1, %xmm0, %xmm0 /* s -= dot                              */

        cmp     %r8, %r9
        jge     .Ldiag

        /* ---- off-diagonal: A[i][j] = s / A[j][j] ------------------------ */
        vdivsd  (%r13,%r9,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%r9,8)
        add     $1, %r9
        add     %r11, %r13
        jmp     .Lcol

        /* ---- diagonal: need s > 0, A[i][i] = sqrt(s) -------------------- */
.Ldiag:
        vxorpd  %xmm2, %xmm2, %xmm2
        vcomisd %xmm2, %xmm0        /* flags from (s ? 0.0)                  */
        jbe     .Lfail              /* s <= 0 or unordered (NaN) -> not PD   */
        vsqrtsd %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%r9,8)

        add     $1, %r8
        add     %r11, %r12
        cmp     %rdi, %r8
        jl      .Lrow

        xor     %eax, %eax          /* success                               */
        vzeroupper
        pop     %r13
        pop     %r12
        ret

.Lfail:
        lea     1(%r8), %rax        /* smallest failing leading block: i+1   */
        vzeroupper
        pop     %r13
        pop     %r12
        ret

        .size   cholesky, .-cholesky
        .section .note.GNU-stack,"",@progbits
