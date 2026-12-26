    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12      /* ni */
    movq    %rsi, %r13      /* nj */
    movq    %rdx, %r14      /* nk */
    movq    %rcx, %r15      /* C base -> current C row */
    movq    %r8,  %rbx      /* A base -> current A row */
    movq    %r9,  %r11      /* B base */

    /* r10 = nj & -4 */
    movq    %r13, %r10
    andq    $-4, %r10

    vpbroadcastq  %xmm1, %ymm5   /* ymm5 = beta */

.Lrow:
    testq   %r12, %r12
    je      .Lrow_end

    /* rcx = C row, r8 = A row (use rbx for A row) */
    movq    %r15, %rcx
    movq    %rbx, %r8

    /* Scale C row by beta */
    /* Vector part: 4 doubles at a time */
    movq    %r10, %rax
    testq   %rax, %rax
    je      .Lscal
.Lsv:
    vmulpd  (%rcx), %ymm5, %ymm2
    vmovupd %ymm2, (%rcx)
    addq    $32, %rcx
    subq    $4, %rax
    jne     .Lsv
.Lscal:
    /* Scalar part for remaining columns */
    movq    %r13, %rax
    andq    $3, %rax
    testq   %rax, %rax
    je      .Lscend
.Lss:
    movsd   (%rcx), %xmm2
    vmulpd  %xmm1, %xmm2
    movsd   %xmm2, (%rcx)
    addq    $8, %rcx
    subq    $1, %rax
    jne     .Lss
.Lscend:

    /* K loop */
    xorl    %eax, %eax      /* k = 0 */
    movq    %r11, %r9       /* r9 = current B row pointer */
.Lk:
    cmpq    %r14, %rax
    je      .Lkend

    /* s = alpha * A[i][k] */
    movq    %rax, %r10
    shlq    $3, %r10
    addq    %r8, %r10
    movsd   (%r10), %xmm2
    vmulpd  %xmm0, %xmm2
    vpbroadcastq  %xmm2, %ymm2

    /* Update C row: C[i][j] += s * B[k][j] */
    movq    %r15, %rcx      /* rcx = start of C row */
    movq    %r10, %rax      /* save k for later? No, we need rax for j counter */
    /* Use rsi as k counter? No, let's use a different approach. */
    /* Actually, we can just use rax for j, and we don't need k anymore in this iteration */
    movq    %r13, %rax      /* rax = nj, j loop counter */

    /* Vector part */
    movq    %r10, %r12      /* r12 = nj & -4 */
    testq   %r12, %r12
    je      .Lkvs
.Lkv:
    vmovupd (%rcx), %ymm4
    vmulpd  (%r9), %ymm2, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm4
    vmovupd %ymm4, (%rcx)
    addq    $32, %rcx
    addq    $32, %r9
    subq    $4, %r12
    jne     .Lkv
.Lkvs:
    /* Scalar part */
    movq    %r13, %r12
    andq    $3, %r12
    testq   %r12, %r12
    je      .Lkadv
.Lks:
    movsd   (%rcx), %xmm4
    movsd   (%r9), %xmm3
    vmulpd  %xmm2, %xmm3
    vaddpd  %xmm4, %xmm3, %xmm4
    movsd   %xmm4, (%rcx)
    addq    $8, %rcx
    addq    $8, %r9
    subq    $1, %r12
    jne     .Lks
.Lkadv:
    /* Advance B row pointer by nj*8 */
    movq    %r13, %r10
    shlq    $3, %r10
    addq    %r10, %r9
    incq    %rax
    cmpq    %r14, %rax
    jl      .Lk
.Lkend:

    /* Advance C and A rows */
    movq    %r13, %r10
    shlq    $3, %r10
    addq    %r10, %r15
    movq    %r14, %r10
    shlq    $3, %r10
    addq    %r10, %rbx
    decq    %r12
    jmp     .Lrow

.Lrow_end:
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
