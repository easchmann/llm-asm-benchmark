    .text
    .globl cholesky
    .type cholesky, @function

/*
   long cholesky(long n, double *A)
     rdi = n, rsi = A  ->  rax = 0 on success, k+1 on failure

   Left-looking Cholesky on the lower triangle of a row-major matrix:

     for j = 0 .. n-1:
         s = Ajj - sum over k<j of Ajk*Ajk
         if not (s > 0): return j+1
         d = sqrt(s);  Ajj = d
         for i = j+1 .. n-1:
             Aij = (Aij - sum over k<j of Aik*Ajk) / d

   Each dot product runs over contiguous memory in both rows, so the k loops
   vectorize directly with 256-bit AVX loads (two accumulators, 8 doubles per
   iteration), with a 4-wide step and a scalar tail.

   Register map:
     rdi = n              r9  = n*8  (row stride in bytes)
     r8  = j              rsi = i
     r10 = row j base     r11 = row i base
     rcx = 8*j  (byte length of the dot-product span)
     rdx = loop bound     xmm14 = d
*/

cholesky:
    mov     %rdi, %r9
    shl     $3, %r9                     /* row stride, bytes */

    xor     %r8d, %r8d                  /* j = 0 */
    mov     %rsi, %r10                  /* base of row 0 */
    xor     %ecx, %ecx                  /* 8*j = 0 */

.Louter:
    mov     %rcx, %rdx
    sub     $32, %rdx                   /* bound for the 4-wide step */

    /* ---------------- diagonal element ---------------- */
    /* s = Ajj - sum of squares of the first j entries of row j */
    vxorpd  %xmm0, %xmm0, %xmm0         /* vector-part sum */
    vxorpd  %xmm1, %xmm1, %xmm1         /* scalar-tail sum */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xor     %eax, %eax                  /* 8*k = 0 */
    cmp     $64, %rcx
    jb      .Ldiag_tail                 /* span shorter than 8 doubles */
    sub     $32, %rdx                   /* bound for the 8-wide body */
.Ldiag_8x:
    vmovupd (%r10,%rax), %ymm4
    vmovupd 32(%r10,%rax), %ymm5
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $64, %rax
    cmp     %rdx, %rax
    jbe     .Ldiag_8x
    add     $32, %rdx                   /* back to the 4-wide bound */
    vaddpd  %ymm3, %ymm2, %ymm2
    cmp     %rdx, %rax
    ja      .Ldiag_hsum
.Ldiag_4x:
    vmovupd (%r10,%rax), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $32, %rax
    cmp     %rdx, %rax
    jbe     .Ldiag_4x
.Ldiag_hsum:
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm0
.Ldiag_tail:
    cmp     %rcx, %rax
    jae     .Ldiag_done
.Ldiag_1x:
    vmovsd  (%r10,%rax), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    add     $8, %rax
    cmp     %rcx, %rax
    jb      .Ldiag_1x
.Ldiag_done:
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r10,%rcx), %xmm14          /* Ajj */
    vsubsd  %xmm0, %xmm14, %xmm14        /* s */

    vxorpd  %xmm6, %xmm6, %xmm6
    vcomisd %xmm6, %xmm14
    jbe     .Lfail                       /* s <= 0 -> not positive definite */
    jp      .Lfail                       /* s is NaN */

    vsqrtsd %xmm14, %xmm14, %xmm14       /* d = sqrt(s) */
    vmovsd  %xmm14, (%r10,%rcx)          /* Ajj = d */

    /* ---------------- rest of column j ---------------- */
    lea     1(%r8), %rsi                 /* i = j+1 */
    cmp     %rdi, %rsi
    jae     .Lnext_j
    lea     (%r10,%r9), %r11             /* base of row j+1 */

.Linner:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xor     %eax, %eax
    cmp     $64, %rcx
    jb      .Lin_tail
    sub     $32, %rdx
.Lin_8x:
    vmovupd (%r10,%rax), %ymm4
    vmovupd 32(%r10,%rax), %ymm5
    vmulpd  (%r11,%rax), %ymm4, %ymm4
    vmulpd  32(%r11,%rax), %ymm5, %ymm5
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $64, %rax
    cmp     %rdx, %rax
    jbe     .Lin_8x
    add     $32, %rdx
    vaddpd  %ymm3, %ymm2, %ymm2
    cmp     %rdx, %rax
    ja      .Lin_hsum
.Lin_4x:
    vmovupd (%r10,%rax), %ymm4
    vmulpd  (%r11,%rax), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    add     $32, %rax
    cmp     %rdx, %rax
    jbe     .Lin_4x
.Lin_hsum:
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm0
.Lin_tail:
    cmp     %rcx, %rax
    jae     .Lin_done
.Lin_1x:
    vmovsd  (%r10,%rax), %xmm4
    vmulsd  (%r11,%rax), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    add     $8, %rax
    cmp     %rcx, %rax
    jb      .Lin_1x
.Lin_done:
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r11,%rcx), %xmm5           /* Aij */
    vsubsd  %xmm0, %xmm5, %xmm5
    vdivsd  %xmm14, %xmm5, %xmm5         /* divide by d */
    vmovsd  %xmm5, (%r11,%rcx)

    add     %r9, %r11                    /* next row */
    inc     %rsi
    cmp     %rdi, %rsi
    jb      .Linner

.Lnext_j:
    add     %r9, %r10                    /* advance to row j+1 */
    add     $8, %rcx
    inc     %r8
    cmp     %rdi, %r8
    jb      .Louter

    xor     %eax, %eax                   /* success */
    vzeroupper
    ret

.Lfail:
    lea     1(%r8), %rax                 /* j + 1 */
    vzeroupper
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
