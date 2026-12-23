    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack arguments after the six pushes.
    movq    56(%rsp), %r10          # B
    movq    64(%rsp), %r11          # C
    movq    72(%rsp), %r12          # D

    # Phase 1: tmp = alpha * A * B.
    movq    %r8, %r13               # current tmp row
    movq    %r9, %r14               # current A row
    movq    %rsi, %r9
    andq    $-4, %r9                # nj rounded down to a multiple of 4
    xorl    %ebx, %ebx              # i = 0

.Lp1_i_test:
    cmpq    %rdi, %rbx
    jae     .Lp2_init

    # Clear tmp[i][0:nj].
    vxorpd  %ymm4, %ymm4, %ymm4
    xorl    %eax, %eax              # j = 0

.Lp1_zero_vector:
    cmpq    %r9, %rax
    jae     .Lp1_zero_tail
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_zero_vector

.Lp1_zero_tail:
    cmpq    %rsi, %rax
    jae     .Lp1_k_setup
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_zero_tail

.Lp1_k_setup:
    xorl    %ebp, %ebp              # k = 0
    movq    %r10, %r15              # row k of B

.Lp1_k_test:
    cmpq    %rdx, %rbp
    jae     .Lp1_i_next

    # s = alpha * A[i][k], then broadcast s.
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2
    xorl    %eax, %eax              # j = 0

.Lp1_j_vector:
    cmpq    %r9, %rax
    jae     .Lp1_j_tail
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_j_vector

.Lp1_j_tail:
    cmpq    %rsi, %rax
    jae     .Lp1_k_next
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r13,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_j_tail

.Lp1_k_next:
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15     # next row of B
    jmp     .Lp1_k_test

.Lp1_i_next:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     # next row of tmp
    leaq    (%r14,%rdx,8), %r14     # next row of A
    jmp     .Lp1_i_test

.Lp2_init:
    # Phase 2: D = beta * D + tmp * C.
    vbroadcastsd %xmm1, %ymm3       # broadcast beta
    movq    %r8, %r13               # current tmp row
    movq    %r12, %r14              # current D row
    movq    %rcx, %r9
    andq    $-4, %r9                # nl rounded down to a multiple of 4
    xorl    %ebx, %ebx              # i = 0

.Lp2_i_test:
    cmpq    %rdi, %rbx
    jae     .Ldone

    # Scale D[i][0:nl] by beta.
    xorl    %eax, %eax              # l = 0

.Lp2_scale_vector:
    cmpq    %r9, %rax
    jae     .Lp2_scale_tail
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_scale_vector

.Lp2_scale_tail:
    cmpq    %rcx, %rax
    jae     .Lp2_j_setup
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_scale_tail

.Lp2_j_setup:
    xorl    %ebp, %ebp              # j = 0
    movq    %r11, %r15              # row j of C

.Lp2_j_test:
    cmpq    %rsi, %rbp
    jae     .Lp2_i_next

    # Broadcast tmp[i][j].
    vmovsd  (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    xorl    %eax, %eax              # l = 0

.Lp2_l_vector:
    cmpq    %r9, %rax
    jae     .Lp2_l_tail
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_l_vector

.Lp2_l_tail:
    cmpq    %rcx, %rax
    jae     .Lp2_j_next
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r14,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_l_tail

.Lp2_j_next:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15     # next row of C
    jmp     .Lp2_j_test

.Lp2_i_next:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     # next row of tmp
    leaq    (%r14,%rcx,8), %r14     # next row of D
    jmp     .Lp2_i_test

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
