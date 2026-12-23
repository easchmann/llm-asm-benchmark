    .text
    .globl trmm
    .type   trmm, @function

/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 *   for i = 0 .. m-1:
 *       for k = i+1 .. m-1:
 *           a = A[k*m + i]
 *           if a != 0: B[i*n + j] += a * B[k*n + j]   for all j
 *       B[i*n + j] *= alpha
 */

trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8            /* m */
    mov     %rsi, %r9            /* n */
    mov     %rdx, %r10           /* A */
    mov     %rcx, %r11           /* B */

    test    %r8, %r8
    jle     .Ldone
    test    %r9, %r9
    jle     .Ldone

    /* broadcast alpha into ymm15 */
    vbroadcastsd %xmm0, %ymm15

    mov     %r9, %r12
    shl     $3, %r12             /* r12 = n*8 = row stride of B in bytes */
    mov     %r8, %r13
    shl     $3, %r13             /* r13 = m*8 = row stride of A in bytes */

    xor     %rbx, %rbx           /* i = 0 */
    mov     %r11, %r14           /* r14 = &B[i*n] */

.Li_loop:
    /* ---- inner: accumulate over k = i+1 .. m-1 ---- */
    lea     1(%rbx), %rbp        /* k = i+1 */
    cmp     %r8, %rbp
    jge     .Lscale

    /* rcx = &A[k*m + i] for k = i+1 */
    mov     %rbp, %rax
    imul    %r13, %rax           /* k*m*8 */
    lea     (%r10,%rax), %rcx
    lea     (%rcx,%rbx,8), %rcx  /* + i*8 */

    /* rdx = &B[k*n] for k = i+1 */
    lea     (%r14,%r12), %rdx

.Lk_loop:
    vmovsd  (%rcx), %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1
    jp      .Lk_do               /* NaN -> do it */
    je      .Lk_next             /* zero -> skip */
.Lk_do:
    vbroadcastsd %xmm1, %ymm1

    /* B[i,:] += a * B[k,:]   over n elements */
    xor     %rax, %rax           /* j = 0 */
    mov     %r9, %rdi
    and     $-16, %rdi           /* n16 = n & ~15 */
    je      .Lv4_head

.Lv16:
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd 32(%r14,%rax,8), %ymm5
    vmovupd 64(%r14,%rax,8), %ymm6
    vmovupd 96(%r14,%rax,8), %ymm7
    vmovupd (%rdx,%rax,8), %ymm8
    vmovupd 32(%rdx,%rax,8), %ymm9
    vmovupd 64(%rdx,%rax,8), %ymm10
    vmovupd 96(%rdx,%rax,8), %ymm11
    vmulpd  %ymm1, %ymm8, %ymm8
    vmulpd  %ymm1, %ymm9, %ymm9
    vmulpd  %ymm1, %ymm10, %ymm10
    vmulpd  %ymm1, %ymm11, %ymm11
    vaddpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm9, %ymm5, %ymm5
    vaddpd  %ymm10, %ymm6, %ymm6
    vaddpd  %ymm11, %ymm7, %ymm7
    vmovupd %ymm4, (%r14,%rax,8)
    vmovupd %ymm5, 32(%r14,%rax,8)
    vmovupd %ymm6, 64(%r14,%rax,8)
    vmovupd %ymm7, 96(%r14,%rax,8)
    add     $16, %rax
    cmp     %rdi, %rax
    jb      .Lv16

.Lv4_head:
    mov     %r9, %rdi
    and     $-4, %rdi            /* n4 = n & ~3 */
    cmp     %rdi, %rax
    jae     .Lv1_head

.Lv4:
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd (%rdx,%rax,8), %ymm8
    vmulpd  %ymm1, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .Lv4

.Lv1_head:
    cmp     %r9, %rax
    jae     .Lk_next

.Lv1:
    vmovsd  (%r14,%rax,8), %xmm4
    vmovsd  (%rdx,%rax,8), %xmm8
    vmulsd  %xmm1, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    inc     %rax
    cmp     %r9, %rax
    jb      .Lv1

.Lk_next:
    add     %r13, %rcx           /* A: next row (+m*8) */
    add     %r12, %rdx           /* B: next row (+n*8) */
    inc     %rbp
    cmp     %r8, %rbp
    jl      .Lk_loop

.Lscale:
    /* B[i,:] *= alpha */
    xor     %rax, %rax
    mov     %r9, %rdi
    and     $-16, %rdi
    je      .Ls4_head

.Ls16:
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd 32(%r14,%rax,8), %ymm5
    vmovupd 64(%r14,%rax,8), %ymm6
    vmovupd 96(%r14,%rax,8), %ymm7
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm7, %ymm7
    vmovupd %ymm4, (%r14,%rax,8)
    vmovupd %ymm5, 32(%r14,%rax,8)
    vmovupd %ymm6, 64(%r14,%rax,8)
    vmovupd %ymm7, 96(%r14,%rax,8)
    add     $16, %rax
    cmp     %rdi, %rax
    jb      .Ls16

.Ls4_head:
    mov     %r9, %rdi
    and     $-4, %rdi
    cmp     %rdi, %rax
    jae     .Ls1_head

.Ls4:
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .Ls4

.Ls1_head:
    cmp     %r9, %rax
    jae     .Li_next

.Ls1:
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    inc     %rax
    cmp     %r9, %rax
    jb      .Ls1

.Li_next:
    add     %r12, %r14           /* next B row */
    inc     %rbx
    cmp     %r8, %rbx
    jl      .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
