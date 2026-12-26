/* call-id: 878296
 * void tri_left_apply(double *X, long cols, const double *L, double factor, long dim)
 *   X = factor * L^T * X ,  L unit lower triangular (dim x dim, column major),
 *   X is dim x cols (column major).
 *
 * y[i] = x[i] + sum_{k>i} L[k][i]*x[k]      (then scaled by factor)
 * L[k][i] lives at L + i*dim + k, so for fixed i the needed entries
 * k = i+1 .. dim-1 are contiguous starting at L + i*(dim+1) + 1.
 * Sweeping i upward is safe in place: row i is written only after every
 * row > i has been consumed.
 *
 * Registers:
 *   r8  = dim            r9  = dim*8 (column stride, bytes)
 *   r15 = 3*dim*8        r10 = base of current column block
 *   r11 = columns left   rbx = i
 *   r12 = &L[i][i]       r13 = &X[i][c]      r14 = dim-1-i
 *   rax = L cursor       rcx = X cursor      rbp = inner count
 *   xmm0 = factor (preserved throughout)
 */
    .text
    .globl  tri_left_apply
    .type   tri_left_apply,@function
    .align  16
tri_left_apply:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rcx, %r8               /* dim  */
    test    %r8, %r8
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    mov     %r8, %r9
    shl     $3, %r9                 /* dim*8 */
    lea     (%r9,%r9,2), %r15       /* 3*dim*8 */

    mov     %rdi, %r10              /* current column block base */
    mov     %rsi, %r11              /* columns remaining */

    cmp     $4, %r11
    jl      .Lcol1

/* ======================= 4 columns at a time ======================= */
    .align  16
.Lblk4:
    xor     %rbx, %rbx              /* i = 0 */
    mov     %rdx, %r12              /* &L[0][0] */
    mov     %r10, %r13              /* &X[0][c] */
    mov     %r8, %r14
    dec     %r14                    /* n = dim-1 */

    .align  16
.Lb4_i:
    lea     8(%r12), %rax           /* &L[i+1][i] */
    lea     8(%r13), %rcx           /* &X[i+1][c] */
    mov     %r14, %rbp              /* n = dim-1-i */

    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vxorpd  %xmm8, %xmm8, %xmm8

    cmp     $8, %rbp
    jl      .Lb4_tl4

    .align  16
.Lb4_l8:
    vmovupd (%rax), %ymm9
    vmovupd 32(%rax), %ymm10

    vmovupd (%rcx), %ymm11
    vmulpd  %ymm9, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm1, %ymm1
    vmovupd 32(%rcx), %ymm12
    vmulpd  %ymm10, %ymm12, %ymm12
    vaddpd  %ymm12, %ymm2, %ymm2

    vmovupd (%rcx,%r9), %ymm13
    vmulpd  %ymm9, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm3, %ymm3
    vmovupd 32(%rcx,%r9), %ymm14
    vmulpd  %ymm10, %ymm14, %ymm14
    vaddpd  %ymm14, %ymm4, %ymm4

    vmovupd (%rcx,%r9,2), %ymm11
    vmulpd  %ymm9, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm5, %ymm5
    vmovupd 32(%rcx,%r9,2), %ymm12
    vmulpd  %ymm10, %ymm12, %ymm12
    vaddpd  %ymm12, %ymm6, %ymm6

    vmovupd (%rcx,%r15), %ymm13
    vmulpd  %ymm9, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm7, %ymm7
    vmovupd 32(%rcx,%r15), %ymm14
    vmulpd  %ymm10, %ymm14, %ymm14
    vaddpd  %ymm14, %ymm8, %ymm8

    add     $64, %rax
    add     $64, %rcx
    sub     $8, %rbp
    cmp     $8, %rbp
    jge     .Lb4_l8

.Lb4_tl4:
    cmp     $4, %rbp
    jl      .Lb4_red
    vmovupd (%rax), %ymm9
    vmovupd (%rcx), %ymm11
    vmulpd  %ymm9, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm1, %ymm1
    vmovupd (%rcx,%r9), %ymm12
    vmulpd  %ymm9, %ymm12, %ymm12
    vaddpd  %ymm12, %ymm3, %ymm3
    vmovupd (%rcx,%r9,2), %ymm13
    vmulpd  %ymm9, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm5, %ymm5
    vmovupd (%rcx,%r15), %ymm14
    vmulpd  %ymm9, %ymm14, %ymm14
    vaddpd  %ymm14, %ymm7, %ymm7
    add     $32, %rax
    add     $32, %rcx
    sub     $4, %rbp

.Lb4_red:
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm8, %ymm7, %ymm7

    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5

    vextractf128 $1, %ymm7, %xmm8
    vaddpd  %xmm8, %xmm7, %xmm7
    vunpckhpd %xmm7, %xmm7, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7

    test    %rbp, %rbp
    jle     .Lb4_st

    .align  16
.Lb4_tail:
    vmovsd  (%rax), %xmm9
    vmovsd  (%rcx), %xmm11
    vmulsd  %xmm9, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm1, %xmm1
    vmovsd  (%rcx,%r9), %xmm12
    vmulsd  %xmm9, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm3, %xmm3
    vmovsd  (%rcx,%r9,2), %xmm13
    vmulsd  %xmm9, %xmm13, %xmm13
    vaddsd  %xmm13, %xmm5, %xmm5
    vmovsd  (%rcx,%r15), %xmm14
    vmulsd  %xmm9, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm7, %xmm7
    add     $8, %rax
    add     $8, %rcx
    dec     %rbp
    jnz     .Lb4_tail

.Lb4_st:
    vaddsd  (%r13), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13)
    vaddsd  (%r13,%r9), %xmm3, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%r9)
    vaddsd  (%r13,%r9,2), %xmm5, %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%r9,2)
    vaddsd  (%r13,%r15), %xmm7, %xmm7
    vmulsd  %xmm0, %xmm7, %xmm7
    vmovsd  %xmm7, (%r13,%r15)

    add     %r9, %r12               /* &L[i+1][i+1] */
    add     $8, %r12
    add     $8, %r13                /* &X[i+1][c]   */
    dec     %r14
    inc     %rbx
    cmp     %r8, %rbx
    jl      .Lb4_i

    lea     (%r10,%r9,4), %r10      /* next 4 columns */
    sub     $4, %r11
    cmp     $4, %r11
    jge     .Lblk4

    test    %r11, %r11
    jle     .Ldone

/* ======================= single column path ======================= */
    .align  16
.Lcol1:
    xor     %rbx, %rbx
    mov     %rdx, %r12
    mov     %r10, %r13
    mov     %r8, %r14
    dec     %r14

    .align  16
.Lc1_i:
    lea     8(%r12), %rax
    lea     8(%r13), %rcx
    mov     %r14, %rbp

    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4

    cmp     $16, %rbp
    jl      .Lc1_tl4

    .align  16
.Lc1_l16:
    vmovupd (%rax), %ymm5
    vmovupd 32(%rax), %ymm6
    vmovupd 64(%rax), %ymm7
    vmovupd 96(%rax), %ymm8
    vmulpd  (%rcx), %ymm5, %ymm5
    vmulpd  32(%rcx), %ymm6, %ymm6
    vmulpd  64(%rcx), %ymm7, %ymm7
    vmulpd  96(%rcx), %ymm8, %ymm8
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4
    add     $128, %rax
    add     $128, %rcx
    sub     $16, %rbp
    cmp     $16, %rbp
    jge     .Lc1_l16

.Lc1_tl4:
    cmp     $4, %rbp
    jl      .Lc1_red
    .align  16
.Lc1_l4:
    vmovupd (%rax), %ymm5
    vmulpd  (%rcx), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    add     $32, %rax
    add     $32, %rcx
    sub     $4, %rbp
    cmp     $4, %rbp
    jge     .Lc1_l4

.Lc1_red:
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    test    %rbp, %rbp
    jle     .Lc1_st
    .align  16
.Lc1_tail:
    vmovsd  (%rax), %xmm5
    vmulsd  (%rcx), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    add     $8, %rax
    add     $8, %rcx
    dec     %rbp
    jnz     .Lc1_tail

.Lc1_st:
    vaddsd  (%r13), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13)

    add     %r9, %r12
    add     $8, %r12
    add     $8, %r13
    dec     %r14
    inc     %rbx
    cmp     %r8, %rbx
    jl      .Lc1_i

    add     %r9, %r10
    dec     %r11
    jnz     .Lcol1

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   tri_left_apply, .-tri_left_apply
    .section .note.GNU-stack,"",@progbits
