    .text
    .globl cholesky
    .type cholesky, @function

/*
   long cholesky(long n, double *A)
     rdi = n, rsi = A

   Cholesky-Banachiewicz, row by row:
     for i = 0 .. n-1:
       for j = 0 .. i-1:
          s = A[i][j] - dot(L[i][0..j-1], L[j][0..j-1])
          A[i][j] = s / A[j][j]
       s = A[i][i] - dot(L[i][0..i-1], L[i][0..i-1])
       if s is not > 0, fail with i+1
       A[i][i] = sqrt(s)

   Only the lower triangle is read; the strict upper triangle is untouched.
*/

cholesky:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13

    movq    %rdi, %r8               /* n */
    movq    %rsi, %r9               /* A */
    testq   %r8, %r8
    jle     .Lok                    /* defensive: n <= 0 -> return 0 */

    movq    %r8, %r10
    shlq    $3, %r10                /* rowbytes = 8*n */

    xorq    %r11, %r11              /* i = 0 */
    movq    %r9, %r12               /* rowi = A + i*rowbytes */

.Lrow_loop:
    /* ---------- off-diagonal entries j = 0 .. i-1 ---------- */
    xorq    %rbx, %rbx              /* j = 0 */
    movq    %r9, %r13               /* rowj = A */

    testq   %r11, %r11
    je      .Ldiag                  /* i == 0 -> nothing to do */

.Lcol_loop:
    /* dot = sum_{k=0}^{j-1} rowi[k]*rowj[k] */
    movq    %rbx, %rcx              /* count = j */
    movq    %r12, %rdx              /* p = rowi */
    movq    %r13, %rbp              /* q = rowj */

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1

    movq    %rcx, %rax
    shrq    $3, %rax                /* number of 8-element blocks */
    testq   %rax, %rax
    je      .Lc_tail4

.Lc_loop8:
    vmovupd (%rdx), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd  (%rbp), %ymm2, %ymm2
    vmulpd  32(%rbp), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $64, %rdx
    addq    $64, %rbp
    decq    %rax
    jne     .Lc_loop8

.Lc_tail4:
    vaddpd  %ymm1, %ymm0, %ymm0
    andq    $7, %rcx
    movq    %rcx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    je      .Lc_hsum
    vmovupd (%rdx), %ymm2
    vmulpd  (%rbp), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rdx
    addq    $32, %rbp

.Lc_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    andq    $3, %rcx
    je      .Lc_done
.Lc_loop1:
    vmovsd  (%rdx), %xmm2
    vmulsd  (%rbp), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rdx
    addq    $8, %rbp
    decq    %rcx
    jne     .Lc_loop1

.Lc_done:
    movq    %rbx, %rax
    vmovsd  (%r12,%rax,8), %xmm3    /* A[i][j] */
    vsubsd  %xmm0, %xmm3, %xmm3     /* s = A[i][j] - dot */
    vdivsd  (%r13,%rax,8), %xmm3, %xmm3   /* / L[j][j] */
    vmovsd  %xmm3, (%r12,%rax,8)

    addq    %r10, %r13              /* rowj += rowbytes */
    incq    %rbx
    cmpq    %r11, %rbx
    jb      .Lcol_loop

.Ldiag:
    /* s = A[i][i] - sum_{k=0}^{i-1} rowi[k]^2 */
    movq    %r11, %rcx              /* count = i */
    movq    %r12, %rdx              /* p = rowi */

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1

    movq    %rcx, %rax
    shrq    $3, %rax
    testq   %rax, %rax
    je      .Ld_tail4

.Ld_loop8:
    vmovupd (%rdx), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd  %ymm2, %ymm2, %ymm2
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $64, %rdx
    decq    %rax
    jne     .Ld_loop8

.Ld_tail4:
    vaddpd  %ymm1, %ymm0, %ymm0
    andq    $7, %rcx
    movq    %rcx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    je      .Ld_hsum
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rdx

.Ld_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    andq    $3, %rcx
    je      .Ld_done
.Ld_loop1:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rdx
    decq    %rcx
    jne     .Ld_loop1

.Ld_done:
    movq    %r11, %rax
    vmovsd  (%r12,%rax,8), %xmm3
    vsubsd  %xmm0, %xmm3, %xmm3     /* s */

    /* require s > 0 (also rejects NaN) */
    vxorpd  %xmm1, %xmm1, %xmm1
    vcmpnlesd %xmm1, %xmm3, %xmm2
    vmovmskpd %xmm2, %edx
    testl   $1, %edx
    je      .Lfail

    vsqrtsd %xmm3, %xmm3, %xmm3
    vmovsd  %xmm3, (%r12,%rax,8)

    addq    %r10, %r12              /* rowi += rowbytes */
    incq    %r11
    cmpq    %r8, %r11
    jb      .Lrow_loop

.Lok:
    xorl    %eax, %eax
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.Lfail:
    leaq    1(%r11), %rax
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
