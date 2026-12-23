    .macro MM3_PRODUCT P, R, Q, X, Y, Z
    movq    \Z, %r12                # Base of Z
    movq    \X, %r13                # Current row of X
    movq    \Y, %r14                # Current row of Y
    movq    \Q, %r10
    andq    $-4, %r10               # Vectorized portion of each row
    xorl    %ebx, %ebx              # i = 0

.Lmm3_i\@:
    cmpq    \P, %rbx
    jae     .Lmm3_done\@

    # Zero X[i][0:q].
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax              # j = 0
.Lmm3_zero_vector\@:
    cmpq    %r10, %rax
    jae     .Lmm3_zero_scalar\@
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_zero_vector\@

.Lmm3_zero_scalar\@:
    cmpq    \Q, %rax
    jae     .Lmm3_start_k\@
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_zero_scalar\@

.Lmm3_start_k\@:
    xorl    %ebp, %ebp              # k = 0
    movq    %r12, %r15              # Current row of Z

.Lmm3_k\@:
    cmpq    \R, %rbp
    jae     .Lmm3_next_i\@

    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax              # j = 0

.Lmm3_j_vector\@:
    cmpq    %r10, %rax
    jae     .Lmm3_j_scalar\@
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm3_j_vector\@

.Lmm3_j_scalar\@:
    cmpq    \Q, %rax
    jae     .Lmm3_next_k\@
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_j_scalar\@

.Lmm3_next_k\@:
    incq    %rbp
    movq    \Q, %r11
    shlq    $3, %r11
    addq    %r11, %r15              # Advance to Z[k+1]
    jmp     .Lmm3_k\@

.Lmm3_next_i\@:
    incq    %rbx
    movq    \Q, %r11
    shlq    $3, %r11
    addq    %r11, %r13              # Advance to X[i+1]
    movq    \R, %r11
    shlq    $3, %r11
    addq    %r11, %r14              # Advance to Y[i+1]
    jmp     .Lmm3_i\@

.Lmm3_done\@:
    .endm

    .text
    .p2align 4
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # E = A * B: p = ni, r = nk, q = nj.
    MM3_PRODUCT %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

    # F = C * D: p = nj, r = nm, q = nl.
    MM3_PRODUCT %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

    # G = E * F: p = ni, r = nj, q = nl.
    MM3_PRODUCT %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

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
