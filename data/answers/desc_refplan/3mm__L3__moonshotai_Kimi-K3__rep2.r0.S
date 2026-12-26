    .text
    .globl  mm3
    .type   mm3, @function

/* ------------------------------------------------------------------ */
/* Matrix product kernel (expanded three times, no function calls):   */
/*   X(p x q) = Y(p x r) * Z(r x q), all row-major doubles.           */
/*   PREG = p register (rows of X/Y)                                  */
/*   RREG = r register (inner dimension)                              */
/*   QREG = q register (columns of X/Z)                               */
/*   XOP  = X base (register or stack slot, zeroed before use)        */
/*   YOP  = Y base                                                    */
/*   ZOP  = Z base                                                    */
/* Registers: rbx = i, rbp = k, rax = j, r10 = q & -4,               */
/*            r12 = Z base, r13 = X row ptr, r14 = Y row ptr,        */
/*            r15 = Z row ptr                                         */
/* ------------------------------------------------------------------ */
.macro MM3PROD PREG, RREG, QREG, XOP, YOP, ZOP
    movq    \XOP, %r13
    movq    \YOP, %r14
    movq    \ZOP, %r12
    movq    \QREG, %r10
    andq    $-4, %r10               /* r10 = q & -4 (vector bound) */
    xorl    %ebx, %ebx              /* i = 0 */
.Lmm3_i\@:
    cmpq    \PREG, %rbx
    jge     .Lmm3_done\@

    /* zero row i of X: vector part then scalar tail */
    xorl    %eax, %eax              /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0
.Lmm3_zv\@:
    cmpq    %r10, %rax
    jge     .Lmm3_zt\@
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_zv\@
.Lmm3_zt\@:
    cmpq    \QREG, %rax
    jge     .Lmm3_zd\@
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_zt\@
.Lmm3_zd\@:

    /* accumulate: for k in [0,r): X[i][j] += Y[i][k] * Z[k][j] */
    movq    %r12, %r15              /* Z row ptr = Z */
    xorl    %ebp, %ebp              /* k = 0 */
.Lmm3_k\@:
    cmpq    \RREG, %rbp
    jge     .Lmm3_kd\@
    vbroadcastsd (%r14,%rbp,8), %ymm0   /* Y[i][k] splat */
    xorl    %eax, %eax              /* j = 0 */
.Lmm3_jv\@:
    cmpq    %r10, %rax
    jge     .Lmm3_jt\@
    vmovupd (%r13,%rax,8), %ymm1
    vmulpd  (%r15,%rax,8), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_jv\@
.Lmm3_jt\@:
    cmpq    \QREG, %rax
    jge     .Lmm3_jd\@
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_jt\@
.Lmm3_jd\@:
    incq    %rbp
    leaq    (%r15,\QREG,8), %r15    /* Z row ptr += 8*q */
    jmp     .Lmm3_k\@
.Lmm3_kd\@:

    leaq    (%r13,\QREG,8), %r13    /* X row ptr += 8*q */
    leaq    (%r14,\RREG,8), %r14    /* Y row ptr += 8*r */
    incq    %rbx
    jmp     .Lmm3_i\@
.Lmm3_done\@:
.endm

/* ------------------------------------------------------------------ */
/* void mm3(long ni, long nj, long nk, long nl, long nm,             */
/*          double *E, const double *A, const double *B,             */
/*          double *F, const double *C, const double *D, double *G)  */
/*                                                                    */
/* rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E                       */
/* on entry: 8(%rsp)=A, 16=B, 24=F, 32=C, 40=D, 48=G                 */
/* after 6 pushes:  56(%rsp)=A, 64=B, 72=F, 80=C, 88=D, 96=G         */
/* ------------------------------------------------------------------ */
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* E = A * B : (ni x nj) = (ni x nk) * (nk x nj) */
    MM3PROD %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

    /* F = C * D : (nj x nl) = (nj x nm) * (nm x nl) */
    MM3PROD %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    /* G = E * F : (ni x nl) = (ni x nj) * (nj x nl) */
    MM3PROD %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
