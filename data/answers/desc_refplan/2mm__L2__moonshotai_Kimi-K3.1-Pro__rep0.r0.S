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

    # Stack-passed arguments after the six pushes.
    movq    56(%rsp), %r10          # B
    movq    64(%rsp), %r11          # C
    movq    72(%rsp), %r12          # D

    # Phase 1: tmp = alpha * A * B.
    movq    %r9, %r14               # Row 0 of A
    movq    %rsi, %r9
    andq    $-4, %r9                # nj rounded down to a multiple of 4
    movq    %r8, %r13               # Row 0 of tmp
    xorl    %ebx, %ebx              # i = 0

.Lmm2_p1_i_loop:
    # Clear the current tmp row.
    vxorpd  %ymm4, %ymm4, %ymm4
    xorl    %eax, %eax              # j = 0

.Lmm2_p1_zero_vector_test:
    cmpq    %r9, %rax
    jge     .Lmm2_p1_zero_scalar_test
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm2_p1_zero_vector_test

.Lmm2_p1_zero_scalar_test:
    cmpq    %rsi, %rax
    jge     .Lmm2_p1_k_begin
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm2_p1_zero_scalar_test

.Lmm2_p1_k_begin:
    xorl    %ebp, %ebp              # k = 0
    movq    %r10, %r15              # Row 0 of B

.Lmm2_p1_k_test:
    cmpq    %rdx, %rbp
    jge     .Lmm2_p1_next_i

    # Broadcast alpha * A[i][k].
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2
    xorl    %eax, %eax              # j = 0

.Lmm2_p1_j_vector_test:
    cmpq    %r9, %rax
    jge     .Lmm2_p1_j_scalar_test
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lmm2_p1_j_vector_test

.Lmm2_p1_j_scalar_test:
    cmpq    %rsi, %rax
    jge     .Lmm2_p1_next_k
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r13,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm2_p1_j_scalar_test

.Lmm2_p1_next_k:
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15     # Next row of B
    jmp     .Lmm2_p1_k_test

.Lmm2_p1_next_i:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     # Next row of tmp
    leaq    (%r14,%rdx,8), %r14     # Next row of A
    cmpq    %rdi, %rbx
    jl      .Lmm2_p1_i_loop

    # Phase 2: D = beta * D + tmp * C.
    vbroadcastsd %xmm1, %ymm3       # Broadcast beta
    movq    %rcx, %r9
    andq    $-4, %r9                # nl rounded down to a multiple of 4
    movq    %r8, %r13               # Row 0 of tmp
    movq    %r12, %r14              # Row 0 of D
    xorl    %ebx, %ebx              # i = 0

.Lmm2_p2_i_loop:
    # Scale the current D row by beta.
    xorl    %eax, %eax              # l = 0

.Lmm2_p2_scale_vector_test:
    cmpq    %r9, %rax
    jge     .Lmm2_p2_scale_scalar_test
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lmm2_p2_scale_vector_test

.Lmm2_p2_scale_scalar_test:
    cmpq    %rcx, %rax
    jge     .Lmm2_p2_j_begin
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lmm2_p2_scale_scalar_test

.Lmm2_p2_j_begin:
    xorl    %ebp, %ebp              # j = 0
    movq    %r11, %r15              # Row 0 of C

.Lmm2_p2_j_test:
    cmpq    %rsi, %rbp
    jge     .Lmm2_p2_next_i

    vbroadcastsd (%r13,%rbp,8), %ymm2   # tmp[i][j]
    xorl    %eax, %eax                  # l = 0

.Lmm2_p2_l_vector_test:
    cmpq    %r9, %rax
    jge     .Lmm2_p2_l_scalar_test
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lmm2_p2_l_vector_test

.Lmm2_p2_l_scalar_test:
    cmpq    %rcx, %rax
    jge     .Lmm2_p2_next_j
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r14,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lmm2_p2_l_scalar_test

.Lmm2_p2_next_j:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15     # Next row of C
    jmp     .Lmm2_p2_j_test

.Lmm2_p2_next_i:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     # Next row of tmp
    leaq    (%r14,%rcx,8), %r14     # Next row of D
    cmpq    %rdi, %rbx
    jl      .Lmm2_p2_i_loop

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
