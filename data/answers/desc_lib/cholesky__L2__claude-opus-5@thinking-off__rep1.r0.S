    .text
    .globl cholesky
    .type   cholesky, @function

/*
 * long cholesky(long n, double *A)
 *   rdi = n, rsi = A
 *
 * Cholesky-Crout, column by column.
 *
 * for j = 0 .. n-1:
 *     s = A[j*n+j] - dot(row_j[0..j-1], row_j[0..j-1])
 *     if (!(s > 0)) return j+1
 *     d = sqrt(s);  A[j*n+j] = d
 *     r = 1/d
 *     for i = j+1 .. n-1:
 *         t = A[i*n+j] - dot(row_i[0..j-1], row_j[0..j-1])
 *         A[i*n+j] = t * r
 */

cholesky:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8               /* r8  = n */
    mov     %rsi, %r9               /* r9  = A */
    lea     0(,%r8,8), %r10         /* r10 = n*8 = row stride in bytes */

    xor     %r11, %r11              /* r11 = j */

.Lcol_loop:
    cmp     %r8, %r11
    jge     .Lsuccess

    /* rbx = &A[j*n]  (base of row j) */
    mov     %r11, %rax
    imul    %r10, %rax              /* rax = j * stride */
    lea     (%r9,%rax), %rbx        /* rbx = row_j */

    /* ---- diagonal: s = A[j][j] - dot(row_j[0..j-1], row_j[0..j-1]) ---- */
    mov     %rbx, %rdi              /* p = row_j */
    mov     %rbx, %rsi              /* q = row_j */
    mov     %r11, %rcx              /* count = j */
    call_dot_diag:
    /* inline dot product: xmm0 = sum_{k=0}^{cnt-1} p[k]*q[k] */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    mov     %rcx, %rdx
    and     $-8, %rdx               /* rdx = cnt rounded down to mult of 8 */
    xor     %rax, %rax
    test    %rdx, %rdx
    jz      .Ldiag_tail_setup
.Ldiag_v8:
    vmovupd (%rdi,%rax,8), %ymm3
    vmovupd 32(%rdi,%rax,8), %ymm4
    vmovupd (%rsi,%rax,8), %ymm5
    vmovupd 32(%rsi,%rax,8), %ymm6
    vmulpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $8, %rax
    cmp     %rdx, %rax
    jl      .Ldiag_v8
.Ldiag_tail_setup:
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm0
    cmp     %rcx, %rax
    jge     .Ldiag_done
.Ldiag_s1:
    vmovsd  (%rdi,%rax,8), %xmm3
    vmulsd  (%rsi,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    add     $1, %rax
    cmp     %rcx, %rax
    jl      .Ldiag_s1
.Ldiag_done:
    /* s = A[j][j] - xmm0 */
    vmovsd  (%rbx,%r11,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1     /* xmm1 = s */

    /* require s > 0 (and not NaN) */
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1           /* compare s with 0 */
    jbe     .Lfail                  /* s <= 0 or unordered -> fail */

    vsqrtsd %xmm1, %xmm1, %xmm1     /* d = sqrt(s) */
    vmovsd  %xmm1, (%rbx,%r11,8)    /* A[j][j] = d */

    vmovsd  .Lone(%rip), %xmm7
    vdivsd  %xmm1, %xmm7, %xmm7     /* xmm7 = 1/d */

    /* ---- column below diagonal ---- */
    lea     1(%r11), %r12           /* i = j+1 */
    cmp     %r8, %r12
    jge     .Lnext_col

    mov     %rbx, %rax
    add     %r10, %rax
    mov     %rax, %r13              /* r13 = row_i pointer = &A[i*n] */

.Lrow_loop:
    /* dot(row_i[0..j-1], row_j[0..j-1]) */
    mov     %r13, %rdi
    mov     %rbx, %rsi
    mov     %r11, %rcx

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    mov     %rcx, %rdx
    and     $-8, %rdx
    xor     %rax, %rax
    test    %rdx, %rdx
    jz      .Lrow_tail_setup
.Lrow_v8:
    vmovupd (%rdi,%rax,8), %ymm3
    vmovupd 32(%rdi,%rax,8), %ymm4
    vmovupd (%rsi,%rax,8), %ymm5
    vmovupd 32(%rsi,%rax,8), %ymm6
    vmulpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm6, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $8, %rax
    cmp     %rdx, %rax
    jl      .Lrow_v8
.Lrow_tail_setup:
    vaddpd  %ymm2, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm0
    cmp     %rcx, %rax
    jge     .Lrow_dot_done
.Lrow_s1:
    vmovsd  (%rdi,%rax,8), %xmm3
    vmulsd  (%rsi,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    add     $1, %rax
    cmp     %rcx, %rax
    jl      .Lrow_s1
.Lrow_dot_done:
    vmovsd  (%r13,%r11,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%r11,8)

    add     %r10, %r13
    add     $1, %r12
    cmp     %r8, %r12
    jl      .Lrow_loop

.Lnext_col:
    add     $1, %r11
    jmp     .Lcol_loop

.Lsuccess:
    vzeroupper
    xor     %eax, %eax
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.Lfail:
    vzeroupper
    lea     1(%r11), %rax
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   cholesky, .-cholesky

    .section .rodata
    .align  8
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
