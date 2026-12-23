    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          # B
    movq    64(%rsp), %r11          # C
    movq    72(%rsp), %r12          # D

    # ---------------- Phase 1: tmp = alpha * A * B ----------------
    movq    %r9, %r14               # r14 = row pointer into A
    movq    %rsi, %r9
    andq    $-4, %r9                # r9 = nj & -4
    xorl    %ebx, %ebx              # i = 0
    movq    %r8, %r13               # r13 = row pointer into tmp

.Lp1_i:
    # zero tmp row i (its contents are undefined)
    vxorpd  %ymm4, %ymm4, %ymm4
    xorl    %eax, %eax              # j = 0
.Lp1_zero_vec:
    cmpq    %r9, %rax
    jae     .Lp1_zero_tail
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_zero_vec
.Lp1_zero_tail:
    cmpq    %rsi, %rax
    jae     .Lp1_k_init
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_zero_tail

.Lp1_k_init:
    xorl    %ebp, %ebp              # k = 0
    movq    %r10, %r15              # r15 = row pointer into B
.Lp1_k:
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2     # s = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2
    xorl    %eax, %eax              # j = 0
.Lp1_j_vec:
    cmpq    %r9, %rax
    jae     .Lp1_j_tail
    vmovupd (%r13,%rax,8), %ymm4    # tmp[i][j..j+3]
    vmovupd (%r15,%rax,8), %ymm5    # B[k][j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_j_vec
.Lp1_j_tail:
    cmpq    %rsi, %rax
    jae     .Lp1_k_next
    vmovsd  (%r13,%rax,8), %xmm4
    vmovsd  (%r15,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_j_tail
.Lp1_k_next:
    leaq    (%r15,%rsi,8), %r15     # next row of B
    incq    %rbp
    cmpq    %rdx, %rbp
    jb      .Lp1_k

    leaq    (%r13,%rsi,8), %r13     # next row of tmp
    leaq    (%r14,%rdx,8), %r14     # next row of A
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Lp1_i

    # ---------------- Phase 2: D = beta * D + tmp * C ----------------
    vbroadcastsd %xmm1, %ymm3       # ymm3 = beta broadcast
    movq    %rcx, %r9
    andq    $-4, %r9                # r9 = nl & -4
    xorl    %ebx, %ebx              # i = 0
    movq    %r8, %r13               # r13 = row pointer into tmp
    movq    %r12, %r14              # r14 = row pointer into D

.Lp2_i:
    # scale D row i by beta
    xorl    %eax, %eax              # l = 0
.Lp2_scale_vec:
    cmpq    %r9, %rax
    jae     .Lp2_scale_tail
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_scale_vec
.Lp2_scale_tail:
    cmpq    %rcx, %rax
    jae     .Lp2_j_init
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_scale_tail

.Lp2_j_init:
    xorl    %ebp, %ebp              # j = 0
    movq    %r11, %r15              # r15 = row pointer into C
.Lp2_j:
    vbroadcastsd (%r13,%rbp,8), %ymm2   # t = tmp[i][j]
    xorl    %eax, %eax              # l = 0
.Lp2_l_vec:
    cmpq    %r9, %rax
    jae     .Lp2_l_tail
    vmovupd (%r14,%rax,8), %ymm4    # D[i][l..l+3]
    vmovupd (%r15,%rax,8), %ymm5    # C[j][l..l+3]
    vmulpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_l_vec
.Lp2_l_tail:
    cmpq    %rcx, %rax
    jae     .Lp2_j_next
    vmovsd  (%r13,%rbp,8), %xmm2
    vmovsd  (%r15,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  (%r14,%rax,8), %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_l_tail
.Lp2_j_next:
    leaq    (%r15,%rcx,8), %r15     # next row of C
    incq    %rbp
    cmpq    %rsi, %rbp
    jb      .Lp2_j

    leaq    (%r13,%rsi,8), %r13     # next row of tmp
    leaq    (%r14,%rcx,8), %r14     # next row of D
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Lp2_i

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
    .size   mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
