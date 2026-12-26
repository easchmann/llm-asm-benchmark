/*
 * mm3:  E = A * B ; F = C * D ; G = E * F   (row-major doubles)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * System V:  ni=rdi  nj=rsi  nk=rdx  nl=rcx  nm=r8  E=r9
 *            A=8(%rsp) B=16(%rsp) F=24(%rsp) C=32(%rsp) D=40(%rsp) G=48(%rsp)
 *            at entry; after 6 pushes they move to 56..96(%rsp).
 */

    .text
    .globl  mm3
    .type   mm3, @function

/*
 * Generic product X (p x q) = Y (p x r) * Z (r x q).
 *   \p \r \q : registers holding the row / inner / column counts
 *   \X \Y \Z : register or memory operand holding the base pointers
 *
 * Register use inside:
 *   rbx = i                r13 = row i of X (steps 8*q)
 *   rbp = k                r14 = row i of Y (steps 8*r)
 *   rax = j                r15 = row k of Z (steps 8*q, reset each i)
 *   r10 = q & -4           r12 = base of Z
 *   ymm0 = broadcast Y[i][k], ymm1 = zero, ymm2 = temp
 */
.macro MMUL p, r, q, X, Y, Z
    mov     \X, %r13
    mov     \Y, %r14
    mov     \Z, %r12
    mov     \q, %r10
    and     $-4, %r10               /* column count rounded down to mul of 4 */
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %ebx, %ebx              /* i = 0 */
.Lmm_i\@:
    /* zero row i of X (contents are undefined / scratch) */
    xor     %eax, %eax              /* j = 0 */
.Lmm_zv\@:
    cmp     %r10, %rax
    jge     .Lmm_zs\@
    vmovupd %ymm1, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lmm_zv\@
.Lmm_zs\@:
    cmp     \q, %rax
    jge     .Lmm_zd\@
    vmovsd  %xmm1, (%r13,%rax,8)
    add     $1, %rax
    jmp     .Lmm_zs\@
.Lmm_zd\@:
    /* for k in 0..r-1: X[i][:] += Y[i][k] * Z[k][:] */
    mov     %r12, %r15              /* Z row pointer = Z */
    xor     %ebp, %ebp              /* k = 0 */
.Lmm_k\@:
    vbroadcastsd (%r14,%rbp,8), %ymm0   /* Y[i][k] in all lanes */
    xor     %eax, %eax              /* j = 0 */
.Lmm_jv\@:
    cmp     %r10, %rax
    jge     .Lmm_js\@
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    add     $4, %rax
    jmp     .Lmm_jv\@
.Lmm_js\@:
    cmp     \q, %rax
    jge     .Lmm_jd\@
    vmovsd  (%r15,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    add     $1, %rax
    jmp     .Lmm_js\@
.Lmm_jd\@:
    lea     (%r15,\q,8), %r15       /* next row of Z */
    add     $1, %rbp
    cmp     \r, %rbp
    jl      .Lmm_k\@
    lea     (%r13,\q,8), %r13       /* next row of X */
    lea     (%r14,\r,8), %r14       /* next row of Y */
    add     $1, %rbx
    cmp     \p, %rbx
    jl      .Lmm_i\@
.endm

mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    /* A=56(%rsp) B=64(%rsp) F=72(%rsp) C=80(%rsp) D=88(%rsp) G=96(%rsp) */

    /* E = A * B : p=ni, r=nk, q=nj */
    MMUL    %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

    /* F = C * D : p=nj, r=nm, q=nl */
    MMUL    %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    /* G = E * F : p=ni, r=nj, q=nl */
    MMUL    %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
