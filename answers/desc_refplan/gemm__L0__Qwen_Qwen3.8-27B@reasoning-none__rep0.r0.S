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

    movq    %r13, %r10
    andq    $-4, %r10       /* r10 = nj & -4 */

    vpbroadcastq  %xmm1, %ymm5   /* ymm5 = beta */

.Lrow:
    testq   %r12, %r12
    je      .Lrow_end

    /* rcx = C row, r8 = A row (use rbx for A row) */
    movq    %r15, %rcx
    movq    %rbx, %r8

    /* Scale C row */
    movq    %r10, %rax
    testq   %rax, %rax
    je      .Lscal
.Lsv:
    vmulpd  0(%rcx), %ymm5, %ymm2
    vmovupd %ymm2, 0(%rcx)
    addq    $32, %rcx
    subq    $4, %rax
    jne     .Lsv
.Lscal:
    movq    %r13, %rax
    andq    $3, %rax
    testq   %rax, %rax
    je      .Lscend
.Lss:
    movapd  0(%rcx), %xmm2
    vmulpd  %xmm1, %xmm2
    vmovapd %xmm2, 0(%rcx)
    addq    $8, %rcx
    subq    $1, %rax
    jne     .Lss
.Lscend:

    /* K loop */
    xorl    %eax, %eax      /* k = 0 */
    movq    %r11, %r9       /* B row */
.Lk:
    cmpq    %r14, %rax
    je      .Lkend

    /* s = alpha * A[i][k] */
    movq    %rax, %r10
    shlq    $3, %r10
    addq    %r8, %r10
    movsd   0(%r10), %xmm2
    vmulpd  %xmm0, %xmm2
    vpbroadcastq  %xmm2, %ymm2

    /* Update C row */
    movq    %r15, %rcx
    movq    %r10, %rax      /* save k in r10, restore later... no, let me use a different approach */
    /* I'll save k in r11 temporarily? No, r11 is B base. Let me save k on stack? No. */
    /* Let me use %rsi for k counter since it's not used. */
    movq    %rax, %rsi      /* rsi = k */
    movq    %r13, %rax      /* rax = j loop counter */
    testq   %rax, %rax
    je      .Lkadv

    /* Vector */
    movq    %r10, %r12      /* r12 = nj&-4 */
    testq   %r12, %r12
    je      .Lkvs
.Lkv:
    vmovupd 0(%rcx), %ymm4
    vmulpd  0(%r9), %ymm2, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm4
    vmovupd %ymm4, 0(%rcx)
    addq    $32, %rcx
    addq    $32, %r9
    subq    $4, %r12
    jne     .Lkv
.Lkvs:
    /* Scalar */
    movq    %r13, %r12
    andq    $3, %r12
    testq   %r12, %r12
    je      .Lkadv
.Lks:
    movapd  0(%rcx), %xmm4
    movapd  0(%r9), %xmm3
    vmulpd  %xmm2, %xmm3
    vaddpd  %xmm4, %xmm3, %xmm4
    vmovapd %xmm4, 0(%rcx)
    addq    $8, %rcx
    addq    $8, %r9
    subq    $1, %r12
    jne     .Lks
.Lkadv:
    /* Advance B row */
    movq    %r13, %r10
    shlq    $3, %r10
    addq    %r10, %r9
    incq    %rsi
    cmpq    %r14, %rsi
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
