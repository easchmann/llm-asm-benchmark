/* bicg: s = A^T r, q = A p, with A n x m row-major.
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 * System V AMD64: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 7th arg r at 8(%rsp).
 * Uses AVX (no FMA, no AVX-512). Scalar tails handle sizes not multiple of 4.
 * Callee-saved registers r12 and r13 are preserved.
 */

    .text
    .globl bicg
    .type  bicg, @function

bicg:
    movq    8(%rsp), %r10              # r (read before pushing anything)
    pushq   %r12
    pushq   %r13

    /* ---- Phase 1a: s[0..m-1] = 0 ---- */
    xorl    %eax, %eax
    vxorpd  %xmm0, %xmm0, %xmm0
1:  leaq    4(%rax), %r11
    cmpq    %rdi, %r11
    ja      2f
    vmovupd %ymm0, (%rcx,%rax,8)
    movq    %r11, %rax
    jmp     1b
2:  cmpq    %rdi, %rax
    jae     3f
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     2b
3:

    /* ---- Phase 1b: s += r[i] * A[i,:] for each row i ---- */
    xorl    %r12d, %r12d               # i = 0
    movq    %rdx, %r13                 # row pointer = A
4:  cmpq    %rsi, %r12
    jae     9f
    vbroadcastsd (%r10,%r12,8), %ymm1  # ri in all lanes
    xorl    %eax, %eax                 # j = 0
5:  leaq    4(%rax), %r11
    cmpq    %rdi, %r11
    ja      6f
    vmovupd (%r13,%rax,8), %ymm2       # A[i, j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%rcx,%rax,8), %ymm3       # s[j..j+3]
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    movq    %r11, %rax
    jmp     5b
6:  cmpq    %rdi, %rax
    jae     7f
    vmovsd  (%r13,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rcx,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
    jmp     6b
7:  leaq    (%r13,%rdi,8), %r13        # next row
    incq    %r12
    jmp     4b
9:

    /* ---- Phase 2: q[i] = dot(A[i,:], p) ---- */
    xorl    %r12d, %r12d               # i = 0
    movq    %rdx, %r13                 # row pointer = A
10: cmpq    %rsi, %r12
    jae     19f
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax                 # j = 0
11: leaq    4(%rax), %r11
    cmpq    %rdi, %r11
    ja      12f
    vmovupd (%r13,%rax,8), %ymm1
    vmulpd  (%r9,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %r11, %rax
    jmp     11b
12: vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0        # horizontal sum in low lane
13: cmpq    %rdi, %rax
    jae     14f
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r9,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     13b
14: vmovsd  %xmm0, (%r8,%r12,8)        # q[i]
    leaq    (%r13,%rdi,8), %r13        # next row
    incq    %r12
    jmp     10b
19:
    vzeroupper
    popq    %r13
    popq    %r12
    ret

    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
