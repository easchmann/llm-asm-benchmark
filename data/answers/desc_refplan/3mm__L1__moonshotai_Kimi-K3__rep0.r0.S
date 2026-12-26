/* mm3:  E = A*B ; F = C*D ; G = E*F   (all row-major doubles)
 *
 * System V args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 *                stack on entry: A=8 B=16 F=24 C=32 D=40 G=48 (%rsp)
 * After pushing 6 callee-saved regs:  A=56 B=64 F=72 C=80 D=88 G=96 (%rsp)
 */

    .text
    .globl  mm3
    .type   mm3, @function

/* X = Y * Z, where X is p x q, Y is p x r, Z is r x q, all row-major.
 * Register use inside:
 *   rbx = i (row), rbp = k, rax = j (column)
 *   r10 = q & -4, r12 = base of Z
 *   r13 = row i of X (advances 8*q), r14 = row i of Y (advances 8*r)
 *   r15 = row k of Z (reset to Z base per i, advances 8*q)
 *   ymm0 = broadcast Y[i][k], ymm1 = temp, ymm2 = zero
 */
.macro MM3PROD p, r, q, X, Y, Z
    movq    \Z, %r12
    movq    \Y, %r14
    movq    \X, %r13
    movq    \q, %r10
    andq    $-4, %r10
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %ebx, %ebx                  /* i = 0 */
.Li_loop\@:
    cmpq    \p, %rbx
    jge     .Li_done\@

    /* X[i][0..q) = 0 */
    xorl    %eax, %eax
.Lzero_v\@:
    cmpq    %r10, %rax
    jge     .Lzero_t\@
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_v\@
.Lzero_t\@:
    cmpq    \q, %rax
    jge     .Lzero_d\@
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .Lzero_t\@
.Lzero_d\@:

    movq    %r12, %r15                  /* Z row pointer = Z base */
    xorl    %ebp, %ebp                  /* k = 0 */
.Lk_loop\@:
    cmpq    \r, %rbp
    jge     .Lk_done\@
    vbroadcastsd (%r14,%rbp,8), %ymm0   /* Y[i][k] */
    xorl    %eax, %eax
.Lj_vec\@:
    cmpq    %r10, %rax
    jge     .Lj_tail\@
    vmovupd (%r15,%rax,8), %ymm1        /* Z[k][j..j+3] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r13,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lj_vec\@
.Lj_tail\@:
    cmpq    \q, %rax
    jge     .Lj_done\@
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lj_tail\@
.Lj_done\@:
    leaq    (%r15,\q,8), %r15           /* next row of Z */
    incq    %rbp
    jmp     .Lk_loop\@
.Lk_done\@:
    leaq    (%r13,\q,8), %r13           /* next row of X */
    leaq    (%r14,\r,8), %r14           /* next row of Y */
    incq    %rbx
    jmp     .Li_loop\@
.Li_done\@:
.endm

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* A=56(%rsp) B=64(%rsp) F=72(%rsp) C=80(%rsp) D=88(%rsp) G=96(%rsp) */

    /* E = A * B : (ni x nk) * (nk x nj) -> ni x nj */
    MM3PROD %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

    /* F = C * D : (nj x nm) * (nm x nl) -> nj x nl */
    MM3PROD %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    /* G = E * F : (ni x nj) * (nj x nl) -> ni x nl */
    MM3PROD %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
