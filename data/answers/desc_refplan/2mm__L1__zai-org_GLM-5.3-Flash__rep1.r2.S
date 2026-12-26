/* void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C,
 *          double *D)
 *
 * tmp = alpha * A * B ;  D = beta * D + tmp * C
 *
 * Fix vs previous version: in phase 2 the column loop counter rbp was
 * wrongly initialized to nj instead of 0, causing one extra iteration
 * reading/writing out of range.  Now initialized to 0.
 */
    .text
    .p2align 4
    .globl mm2
    .type mm2, @function
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi                    /* save ni */
    push %rcx                    /* save nl */
    /* stack: 0(%rsp)=nl, 8(%rsp)=ni,
       64(%rsp)=ret, 72(%rsp)=B, 80(%rsp)=C, 88(%rsp)=D */

    movq  %rsi, %rdi
    shlq  $3, %rdi               /* rdi = 8*nj (row stride of tmp and B) */
    movq  %r9, %r12              /* r12 = A row pointer */
    movq  %r8, %r13              /* r13 = tmp row pointer (r8 keeps tmp base) */
    movq  72(%rsp), %r11         /* r11 = B base */
    movq  %rsi, %r9
    andq  $-4, %r9               /* r9 = nj & -4 */
    movq  %rsi, %r10
    andl  $3, %r10d              /* r10 = nj & 3 */
    movq  %rdx, %r14
    shlq  $3, %r14               /* r14 = 8*nk (A row stride) */
    vbroadcastsd %xmm0, %ymm3    /* ymm3 = alpha broadcast */
    movq  8(%rsp), %rbx          /* rbx = ni (row counter for phase 1) */

/* ---------------- Phase 1: tmp = alpha * A * B ---------------- */
.Lrow1:
    /* zero the tmp row */
    vxorps %ymm2, %ymm2, %ymm2
    movq  %r9, %rcx
    shrq  $2, %rcx
    movq  %r13, %rax
    je    .Lzt0
.Lzv1:
    vmovups %ymm2, (%rax)
    addq  $32, %rax
    decq  %rcx
    jne   .Lzv1
.Lzt0:
    testq %r10, %r10
    je    .Lzt2
    leaq  (%r13,%r9,8), %rax
    movl  %r10d, %ecx
.Lzt1:
    vmovsd %xmm2, (%rax)
    addq  $8, %rax
    decl  %ecx
    jne   .Lzt1
.Lzt2:
    xorl  %ebp, %ebp             /* k = 0 */
    movq  %r11, %r15             /* r15 = B row pointer */
.Lk1:
    vbroadcastsd (%r12,%rbp,8), %ymm2
    vmulpd %ymm3, %ymm2, %ymm2   /* ymm2 = alpha * A[i][k], broadcast */
    xorl  %eax, %eax             /* j = 0 */
    testq %r9, %r9
    je    .Ljv1d
.Ljv1:
    vmovups (%r15,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4   /* s * B[k][j..j+3] */
    vmovups (%r13,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovups %ymm5, (%r13,%rax,8)
    addq  $4, %rax
    cmpq  %r9, %rax
    jb    .Ljv1
.Ljv1d:
    testq %r10, %r10
    je    .Ljt1d
    movq  %r9, %rax
    movl  %r10d, %ecx
.Ljt1:
    vmovsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vmovsd (%r13,%rax,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)
    incq  %rax
    decl  %ecx
    jne   .Ljt1
.Ljt1d:
    addq  %rdi, %r15             /* next row of B */
    incq  %rbp
    cmpq  %rdx, %rbp             /* k < nk ? */
    jb    .Lk1
    addq  %rdi, %r13             /* next row of tmp */
    addq  %r14, %r12             /* next row of A */
    decq  %rbx
    jne   .Lrow1

/* ---------------- Phase 2: D = beta * D + tmp * C ---------------- */
    movq  8(%rsp), %rbx          /* rbx = ni */
    movq  0(%rsp), %rdx          /* rdx = nl */
    movq  80(%rsp), %r11         /* r11 = C base */
    movq  88(%rsp), %r12         /* r12 = D row pointer */
    movq  %r8, %r13              /* r13 = tmp row pointer (r8 kept tmp base) */
    movq  %rdx, %r9
    andq  $-4, %r9               /* r9 = nl & -4 */
    movq  %rdx, %r10
    andl  $3, %r10d              /* r10 = nl & 3 */
    movq  %rdx, %r14
    shlq  $3, %r14               /* r14 = 8*nl (C and D row stride) */
    vbroadcastsd %xmm1, %ymm3    /* ymm3 = beta broadcast */

.Lrow2:
    /* scale the D row by beta */
    movq  %r9, %rcx
    shrq  $2, %rcx
    movq  %r12, %rax
    je    .Ldt0
.Ldv2:
    vmovups (%rax), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovups %ymm4, (%rax)
    addq  $32, %rax
    decq  %rcx
    jne   .Ldv2
.Ldt0:
    testq %r10, %r10
    je    .Ldt2
    leaq  (%r12,%r9,8), %rax
    movl  %r10d, %ecx
.Ldt1:
    vmovsd (%rax), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rax)
    addq  $8, %rax
    decl  %ecx
    jne   .Ldt1
.Ldt2:
    xorl  %ebp, %ebp             /* j = 0  (FIXED: was set to nj before) */
    movq  %r11, %r15             /* r15 = C row pointer */
.Lj2:
    vbroadcastsd (%r13,%rbp,8), %ymm2   /* ymm2 = tmp[i][j] broadcast */
    xorl  %eax, %eax             /* l = 0 */
    testq %r9, %r9
    je    .Llv2d
.Llv2:
    vmovups (%r15,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4   /* t * C[j][l..l+3] */
    vmovups (%r12,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovups %ymm5, (%r12,%rax,8)
    addq  $4, %rax
    cmpq  %r9, %rax
    jb    .Llv2
.Llv2d:
    testq %r10, %r10
    je    .Llt2d
    movq  %r9, %rax
    movl  %r10d, %ecx
.Llt2:
    vmovsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vmovsd (%r12,%rax,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r12,%rax,8)
    incq  %rax
    decl  %ecx
    jne   .Llt2
.Llt2d:
    addq  %r14, %r15             /* next row of C */
    incq  %rbp
    cmpq  %rsi, %rbp             /* j < nj ? */
    jb    .Lj2
    addq  %rdi, %r13             /* next row of tmp */
    addq  %r14, %r12             /* next row of D */
    decq  %rbx
    jne   .Lrow2

    vzeroupper
    pop   %rcx
    pop   %rdi
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbp
    pop   %rbx
    ret
    .size mm2, .-mm2
