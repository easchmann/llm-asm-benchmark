    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta */
    movq    %rsi, %rbx
    andq    $-4, %rbx          /* rbx = m & ~3 */
    movq    %rsi, %r14         /* r14 = m */

    /* Outer loop: i = 0 to n-1 */
    xorl    %edx, %edx         /* i = 0 */
    movq    %rdx, %r9          /* r9 = C (current C row pointer) */
    movq    %rcx, %r8          /* r8 = A (current A row i pointer) */

.Louter:
    cmpq    %rdi, %rdx
    jge     .Ldone

    /* Inner loop: j = 0 to i */
    xorl    %r11d, %r11d       /* j = 0 */
    movq    %rcx, %r10         /* r10 = A (row 0 pointer) */

.Linner:
    cmpq    %rdx, %r11
    jg      .Lnext_i

    /* Compute dot = sum_{k=0}^{m-1} A[i][k] * A[j][k] */
    vpxor   %ymm2, %ymm2, %ymm2

    /* Vector part: 4 doubles at a time */
    testq   %rbx, %rbx
    jz      .Lscalar_dot

    movq    %r8, %r12          /* r12 = ptr to A[i][0] */
    movq    %r10, %r13         /* r13 = ptr to A[j][0] */
    movq    %rbx, %rax         /* rax = counter for vector loop (number of elements, not words) */

.Lvec_loop:
    vmovupd (%r12), %ymm3
    vmovupd (%r13), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %rax
    jnz     .Lvec_loop

.Lscalar_dot:
    /* Scalar part from rbx to m-1 */
    movq    %rbx, %rax
    cmpq    %r14, %rax
    jge     .Lend_dot

    leaq    (%r8,%rax,8), %r12
    leaq    (%r10,%rax,8), %r13

.Lscalar_loop:
    vmovsd  (%r12), %xmm5
    vmulsd  (%r13), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    addq    $8, %r12
    addq    $8, %r13
    incq    %rax
    cmpq    %r14, %rax
    jl      .Lscalar_loop

.Lend_dot:
    /* Reduce ymm2 to scalar in xmm4 */
    vextractf128 $1, %ymm2, %xmm3
    vextractf128 $0, %ymm2, %xmm4
    vaddpd   %xmm3, %xmm4, %xmm4
    unpckhpd %xmm4, %xmm4
    vaddsd   %xmm4, %xmm4, %xmm4

    /* C[i][j] = beta * C[i][j] + alpha * dot */
    /* r9 points to start of row i of C, r11 is j */
    leaq    (%r9,%r11,8), %r12
    vmovsd  (%r12), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmulsd  %xmm4, %xmm0, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm5
    vmovsd  %xmm5, (%r12)

    /* Next j */
    incq    %r11
    leaq    (%r10,%r14,8), %r10
    jmp     .Linner

.Lnext_i:
    incq    %rdx
    leaq    (%r9,%rdi,8), %r9
    leaq    (%r8,%r14,8), %r8
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
