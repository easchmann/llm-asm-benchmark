/* atax: y = A^T * (A * x)
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * A is m x n row-major; x, y have n elements; tmp has m elements.
 *
 * SysV AMD64, AVX/AVX2 (no AVX-512, no FMA).
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14

        mov     %rdi, %r10              /* m */
        mov     %rsi, %r11              /* n */
        /* A = rdx, x = rcx, y = r8, tmp = r9 */

/* ---------------------------------------------------------------- */
/* y[0..n-1] = 0                                                     */
/* ---------------------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %rax, %rax
        mov     %r11, %rbx
        and     $-4, %rbx               /* n rounded down to mult of 4 */
        test    %rbx, %rbx
        jz      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm0, (%r8,%rax,8)
        add     $4, %rax
        cmp     %rbx, %rax
        jb      .Lzero_vec
.Lzero_tail:
        cmp     %r11, %rax
        jae     .Lzero_done
.Lzero_sc:
        vmovsd  %xmm0, (%r8,%rax,8)
        inc     %rax
        cmp     %r11, %rax
        jb      .Lzero_sc
.Lzero_done:

/* ---------------------------------------------------------------- */
/* row loop                                                          */
/* ---------------------------------------------------------------- */
        xor     %r12, %r12              /* i = 0            */
        mov     %rdx, %r13              /* row = A          */

.Lrow:
        cmp     %r10, %r12
        jae     .Ldone

/* ---------------- pass 1: tmp[i] = sum_j A[i][j]*x[j] ------------- */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4

        xor     %rax, %rax
        mov     %r11, %r14
        and     $-16, %r14
        test    %r14, %r14
        jz      .Ldot4_prep
.Ldot16:
        vmovupd   (%r13,%rax,8), %ymm5
        vmovupd 32(%r13,%rax,8), %ymm6
        vmovupd 64(%r13,%rax,8), %ymm7
        vmovupd 96(%r13,%rax,8), %ymm8
        vmulpd    (%rcx,%rax,8), %ymm5, %ymm5
        vmulpd  32(%rcx,%rax,8), %ymm6, %ymm6
        vmulpd  64(%rcx,%rax,8), %ymm7, %ymm7
        vmulpd  96(%rcx,%rax,8), %ymm8, %ymm8
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        vaddpd  %ymm8, %ymm4, %ymm4
        add     $16, %rax
        cmp     %r14, %rax
        jb      .Ldot16

.Ldot4_prep:
        mov     %r11, %r14
        and     $-4, %r14
        cmp     %r14, %rax
        jae     .Ldot_hsum
.Ldot4:
        vmovupd (%r13,%rax,8), %ymm5
        vmulpd  (%rcx,%rax,8), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        add     $4, %rax
        cmp     %r14, %rax
        jb      .Ldot4

.Ldot_hsum:
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1     /* xmm1 = partial dot (scalar) */

        cmp     %r11, %rax
        jae     .Ldot_done
.Ldot1:
        vmovsd  (%r13,%rax,8), %xmm5
        vmulsd  (%rcx,%rax,8), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm1, %xmm1
        inc     %rax
        cmp     %r11, %rax
        jb      .Ldot1
.Ldot_done:
        vmovsd  %xmm1, (%r9,%r12,8)     /* tmp[i] */
        vbroadcastsd %xmm1, %ymm0       /* ymm0 = tmp[i] in all lanes */

/* ---------------- pass 2: y[j] += A[i][j]*tmp[i] ----------------- */
        xor     %rax, %rax
        mov     %r11, %r14
        and     $-16, %r14
        test    %r14, %r14
        jz      .Ly4_prep
.Ly16:
        vmovupd   (%r13,%rax,8), %ymm5
        vmovupd 32(%r13,%rax,8), %ymm6
        vmovupd 64(%r13,%rax,8), %ymm7
        vmovupd 96(%r13,%rax,8), %ymm8
        vmulpd  %ymm0, %ymm5, %ymm5
        vmulpd  %ymm0, %ymm6, %ymm6
        vmulpd  %ymm0, %ymm7, %ymm7
        vmulpd  %ymm0, %ymm8, %ymm8
        vaddpd    (%r8,%rax,8), %ymm5, %ymm5
        vaddpd  32(%r8,%rax,8), %ymm6, %ymm6
        vaddpd  64(%r8,%rax,8), %ymm7, %ymm7
        vaddpd  96(%r8,%rax,8), %ymm8, %ymm8
        vmovupd %ymm5,   (%r8,%rax,8)
        vmovupd %ymm6, 32(%r8,%rax,8)
        vmovupd %ymm7, 64(%r8,%rax,8)
        vmovupd %ymm8, 96(%r8,%rax,8)
        add     $16, %rax
        cmp     %r14, %rax
        jb      .Ly16

.Ly4_prep:
        mov     %r11, %r14
        and     $-4, %r14
        cmp     %r14, %rax
        jae     .Ly1_prep
.Ly4:
        vmovupd (%r13,%rax,8), %ymm5
        vmulpd  %ymm0, %ymm5, %ymm5
        vaddpd  (%r8,%rax,8), %ymm5, %ymm5
        vmovupd %ymm5, (%r8,%rax,8)
        add     $4, %rax
        cmp     %r14, %rax
        jb      .Ly4

.Ly1_prep:
        cmp     %r11, %rax
        jae     .Lrow_next
.Ly1:
        vmovsd  (%r13,%rax,8), %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  (%r8,%rax,8), %xmm5, %xmm5
        vmovsd  %xmm5, (%r8,%rax,8)
        inc     %rax
        cmp     %r11, %rax
        jb      .Ly1

.Lrow_next:
        lea     (%r13,%r11,8), %r13     /* row += n */
        inc     %r12
        jmp     .Lrow

.Ldone:
        vzeroupper
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
