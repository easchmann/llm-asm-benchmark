/* call-id: 034401 */
/* void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 *   for i in [0,n):
 *     for j in [0,i]:
 *       C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]
 *
 * Register usage inside the loops:
 *   r8  = i
 *   r9  = &A[i*m]
 *   r10 = &C[i*n]
 *   r11 = j
 *   rbx = &A[j*m]
 *   r13 = &A[(j+1)*m]       (only in the 2-column kernel)
 *   r12 = m*8               (row stride of A, in bytes)
 *   r14 = m-4               (limit for the 4-wide block)
 *   r15 = m-8               (limit for the 8-wide block)
 *   rax = k
 *   xmm0 = alpha, xmm1 = beta (never clobbered)
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        test    %rdi, %rdi
        jle     .Ldone
        test    %rsi, %rsi
        jle     .Ldone

        mov     %rsi, %r12
        shl     $3, %r12                /* m*8 : byte stride of A rows */
        mov     %rsi, %r14
        sub     $4, %r14                /* m-4 */
        mov     %rsi, %r15
        sub     $8, %r15                /* m-8 */

        xor     %r8, %r8                /* i = 0 */
        mov     %rcx, %r9               /* Ai = A        */
        mov     %rdx, %r10              /* Ci = C        */

        .p2align 4
.Li_loop:
        xor     %r11, %r11              /* j = 0 */
        mov     %rcx, %rbx              /* Aj = A */

/* ---------------- two columns at a time ---------------- */
        .p2align 4
.Lj_pair_check:
        lea     1(%r11), %rax
        cmp     %r8, %rax
        jg      .Lj_single_check        /* j+1 > i -> no room for a pair */

        lea     (%rbx,%r12,1), %r13     /* Aj1 = Aj0 + m*8 */

        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        xor     %rax, %rax              /* k = 0 */

        .p2align 4
.Lp8:
        cmp     %r15, %rax
        jg      .Lp4
        vmovupd (%r9,%rax,8), %ymm6
        vmovupd 32(%r9,%rax,8), %ymm7
        vmovupd (%rbx,%rax,8), %ymm8
        vmovupd 32(%rbx,%rax,8), %ymm9
        vmulpd  %ymm6, %ymm8, %ymm8
        vmulpd  %ymm7, %ymm9, %ymm9
        vmovupd (%r13,%rax,8), %ymm10
        vmovupd 32(%r13,%rax,8), %ymm11
        vaddpd  %ymm8, %ymm2, %ymm2
        vaddpd  %ymm9, %ymm3, %ymm3
        vmulpd  %ymm6, %ymm10, %ymm10
        vmulpd  %ymm7, %ymm11, %ymm11
        vaddpd  %ymm10, %ymm4, %ymm4
        vaddpd  %ymm11, %ymm5, %ymm5
        add     $8, %rax
        jmp     .Lp8

        .p2align 4
.Lp4:
        cmp     %r14, %rax
        jg      .Lp_red
        vmovupd (%r9,%rax,8), %ymm6
        vmovupd (%rbx,%rax,8), %ymm8
        vmovupd (%r13,%rax,8), %ymm10
        vmulpd  %ymm6, %ymm8, %ymm8
        vmulpd  %ymm6, %ymm10, %ymm10
        vaddpd  %ymm8, %ymm2, %ymm2
        vaddpd  %ymm10, %ymm4, %ymm4
        add     $4, %rax

.Lp_red:
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm4, %ymm4
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2     /* s0 */
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4     /* s1 */

        .p2align 4
.Lp_tail:
        cmp     %rsi, %rax
        jge     .Lp_store
        vmovsd  (%r9,%rax,8), %xmm6
        vmovsd  (%rbx,%rax,8), %xmm8
        vmovsd  (%r13,%rax,8), %xmm10
        vmulsd  %xmm6, %xmm8, %xmm8
        vmulsd  %xmm6, %xmm10, %xmm10
        vaddsd  %xmm8, %xmm2, %xmm2
        vaddsd  %xmm10, %xmm4, %xmm4
        inc     %rax
        jmp     .Lp_tail

.Lp_store:
        vmulsd  %xmm0, %xmm2, %xmm2             /* alpha*s0 */
        vmulsd  %xmm0, %xmm4, %xmm4             /* alpha*s1 */
        vmovsd  (%r10,%r11,8), %xmm6
        vmovsd  8(%r10,%r11,8), %xmm7
        vmulsd  %xmm1, %xmm6, %xmm6             /* beta*C0 */
        vmulsd  %xmm1, %xmm7, %xmm7             /* beta*C1 */
        vaddsd  %xmm2, %xmm6, %xmm6
        vaddsd  %xmm4, %xmm7, %xmm7
        vmovsd  %xmm6, (%r10,%r11,8)
        vmovsd  %xmm7, 8(%r10,%r11,8)

        add     $2, %r11
        lea     (%rbx,%r12,2), %rbx     /* Aj += 2 rows */
        jmp     .Lj_pair_check

/* ---------------- possible single leftover column ---------------- */
        .p2align 4
.Lj_single_check:
        cmp     %r8, %r11
        jg      .Lj_done                /* j > i -> row finished */

        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xor     %rax, %rax

        .p2align 4
.Ls8:
        cmp     %r15, %rax
        jg      .Ls4
        vmovupd (%r9,%rax,8), %ymm6
        vmovupd 32(%r9,%rax,8), %ymm7
        vmulpd  (%rbx,%rax,8), %ymm6, %ymm6
        vmulpd  32(%rbx,%rax,8), %ymm7, %ymm7
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        add     $8, %rax
        jmp     .Ls8

        .p2align 4
.Ls4:
        cmp     %r14, %rax
        jg      .Ls_red
        vmovupd (%r9,%rax,8), %ymm6
        vmulpd  (%rbx,%rax,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        add     $4, %rax

.Ls_red:
        vaddpd  %ymm3, %ymm2, %ymm2
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

        .p2align 4
.Ls_tail:
        cmp     %rsi, %rax
        jge     .Ls_store
        vmovsd  (%r9,%rax,8), %xmm6
        vmulsd  (%rbx,%rax,8), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2
        inc     %rax
        jmp     .Ls_tail

.Ls_store:
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  (%r10,%r11,8), %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vaddsd  %xmm2, %xmm6, %xmm6
        vmovsd  %xmm6, (%r10,%r11,8)

.Lj_done:
        inc     %r8
        add     %r12, %r9               /* Ai += m*8 */
        lea     (%r10,%rdi,8), %r10     /* Ci += n*8 */
        cmp     %rdi, %r8
        jl      .Li_loop

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
