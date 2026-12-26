    .text
    .globl gemm
    .p2align 4

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12    /* r12 = ni */
    movq    %rsi, %r13    /* r13 = nj */
    movq    %rdx, %r14    /* r14 = nk */

    /* rbx = nj & -4 */
    movq    %r13, %rax
    andq    $-4, %rax
    movq    %rax, %rbx

    /* ymm5 = beta broadcast */
    vpbroadcastq  %xmm1, %ymm5

    movq    %rcx, %r10    /* r10 = C row ptr */
    movq    %r8,  %r11    /* r11 = A row ptr */

    cmpq    $1, %r12
    jl      .Ldone

.Lrow_loop:
    /* Scale C row by beta */
    movq    %r10, %rax
    movq    %rbx, %rcx
    cmpq    $0, %rcx
    jle     .Lscale_sc

.Lscale_vec:
    vmovupd %ymm5, (%rax)
    vmulpd  %ymm5, (%rax), %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jne     .Lscale_vec

.Lscale_sc:
    vzeroupper
    movq    %r13, %rcx
    subq    %rbx, %rcx
    testq   %rcx, %rcx
    jz      .Lk_loop

.Lscale_sc_loop:
    vmulsd  (%rax), %xmm1, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    subq    $1, %rcx
    jne     .Lscale_sc_loop

.Lk_loop:
    movq    %r14, %rax
    testq   %rax, %rax
    jle     .Lnext_row

    movq    %r9, %r15     /* r15 = B row ptr */
    movq    %r13, %rsi
    shlq    $3, %rsi      /* rsi = 8*nj */

.Lk_iter:
    vmulsd  (%r11), %xmm0, %xmm3
    vpbroadcastq  %xmm3, %ymm2

    movq    %r10, %rax
    movq    %rbx, %rcx
    cmpq    $0, %rcx
    jle     .Lk_sc

.Lk_vec:
    vmovupd (%r15), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, (%rax), %ymm3
    vmovupd %ymm3, (%rax)
    addq    $32, %rax
    addq    $32, %r15
    subq    $4, %rcx
    jne     .Lk_vec

.Lk_sc:
    vzeroupper
    movq    %r13, %rcx
    subq    %rbx, %rcx
    testq   %rcx, %rcx
    jz      .Lk_adv

.Lk_sc_loop:
    vmulsd  (%r15), %xmm3, %xmm4
    vaddsd  (%rax), %xmm4, %xmm4
    vmovsd  %xmm4, (%rax)
    addq    $8, %rax
    addq    $8, %r15
    subq    $1, %rcx
    jne     .Lk_sc_loop

.Lk_adv:
    addq    $8, %r11
    addq    %rsi, %r15
    subq    $1, %r14
    jle     .Lnext_row
    jmp     .Lk_iter

.Lnext_row:
    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %r10

    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %r11

    subq    $1, %r12
    jle     .Ldone

    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
