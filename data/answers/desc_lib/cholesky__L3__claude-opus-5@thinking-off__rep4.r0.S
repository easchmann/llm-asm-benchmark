    .text
    .globl cholesky
    .type   cholesky, @function

/* long cholesky(long n, double *A)
 *
 * rdi = n
 * rsi = A
 *
 * Cholesky-Banachiewicz, row by row:
 *   for i in 0..n-1:
 *     for j in 0..i-1:
 *       s = A[i][j] - dot(L[i][0..j-1], L[j][0..j-1])
 *       A[i][j] = s / L[j][j]
 *     s = A[i][i] - dot(L[i][0..i-1], L[i][0..i-1])
 *     if (!(s > 0)) return i+1
 *     A[i][i] = sqrt(s)
 */

cholesky:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8               /* n */
    mov     %rsi, %r9               /* A */
    test    %r8, %r8
    jle     .Lret_ok                /* n <= 0 : nothing to do */

    lea     0(,%r8,8), %r10         /* rowbytes = n*8 */

    xor     %r11, %r11              /* i = 0 */
    mov     %r9, %r12               /* rowi = A + i*rowbytes */

/* ================= loop over rows i ================= */
.Lrow_loop:
    xor     %rbx, %rbx              /* j = 0 */
    mov     %r9, %r13               /* rowj = A + j*rowbytes */

    cmp     %r11, %rbx
    jge     .Ldiag                  /* i == 0 -> straight to diagonal */

/* ----------------- loop over columns j < i ----------------- */
.Lcol_loop:
    /* dot product of rowi[0..j-1] and rowj[0..j-1] */
    xor     %rcx, %rcx              /* k = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    mov     %rbx, %rax              /* len = j */
    and     $-8, %rax               /* multiple of 8 */
    jz      .Ldot_tail4_pre

.Ldot_loop8:
    vmovupd (%r12,%rcx,8), %ymm1
    vmovupd 32(%r12,%rcx,8), %ymm2
    vmovupd (%r13,%rcx,8), %ymm3
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd 32(%r13,%rcx,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm5, %ymm5
    add     $8, %rcx
    cmp     %rax, %rcx
    jb      .Ldot_loop8

.Ldot_tail4_pre:
    vaddpd  %ymm5, %ymm4, %ymm4
    mov     %rbx, %rax
    and     $-4, %rax
    cmp     %rax, %rcx
    jae     .Ldot_reduce

.Ldot_loop4:
    vmovupd (%r12,%rcx,8), %ymm1
    vmovupd (%r13,%rcx,8), %ymm3
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    add     $4, %rcx
    cmp     %rax, %rcx
    jb      .Ldot_loop4

.Ldot_reduce:
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm0     /* xmm0 = partial sum */

    cmp     %rbx, %rcx
    jae     .Ldot_done

.Ldot_loop1:
    vmovsd  (%r12,%rcx,8), %xmm1
    vmulsd  (%r13,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $1, %rcx
    cmp     %rbx, %rcx
    jb      .Ldot_loop1

.Ldot_done:
    /* s = A[i][j] - dot */
    vmovsd  (%r12,%rbx,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    /* divide by L[j][j] = rowj[j] */
    vdivsd  (%r13,%rbx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rbx,8)

    add     $1, %rbx
    add     %r10, %r13
    cmp     %r11, %rbx
    jb      .Lcol_loop

/* ----------------- diagonal element ----------------- */
.Ldiag:
    xor     %rcx, %rcx              /* k = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    mov     %r11, %rax              /* len = i */
    and     $-8, %rax
    jz      .Ldg_tail4_pre

.Ldg_loop8:
    vmovupd (%r12,%rcx,8), %ymm1
    vmovupd 32(%r12,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm1, %ymm1
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm5, %ymm5
    add     $8, %rcx
    cmp     %rax, %rcx
    jb      .Ldg_loop8

.Ldg_tail4_pre:
    vaddpd  %ymm5, %ymm4, %ymm4
    mov     %r11, %rax
    and     $-4, %rax
    cmp     %rax, %rcx
    jae     .Ldg_reduce

.Ldg_loop4:
    vmovupd (%r12,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    add     $4, %rcx
    cmp     %rax, %rcx
    jb      .Ldg_loop4

.Ldg_reduce:
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm0

    cmp     %r11, %rcx
    jae     .Ldg_done

.Ldg_loop1:
    vmovsd  (%r12,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $1, %rcx
    cmp     %r11, %rcx
    jb      .Ldg_loop1

.Ldg_done:
    vmovsd  (%r12,%r11,8), %xmm1    /* A[i][i] */
    vsubsd  %xmm0, %xmm1, %xmm1     /* s */

    /* require s > 0 (this also rejects NaN) */
    vxorpd  %xmm2, %xmm2, %xmm2
    vcomisd %xmm2, %xmm1
    jbe     .Lfail

    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%r11,8)

    add     $1, %r11
    add     %r10, %r12
    cmp     %r8, %r11
    jb      .Lrow_loop

.Lret_ok:
    vzeroupper
    xor     %eax, %eax
    jmp     .Ldone

.Lfail:
    vzeroupper
    lea     1(%r11), %rax           /* k + 1 */

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
