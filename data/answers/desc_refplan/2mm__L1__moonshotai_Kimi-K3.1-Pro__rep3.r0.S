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
    movq    %r8, %r13               # Current tmp row
    movq    %r9, %r14               # Current A row
    movq    %rsi, %r9
    andq    $-4, %r9                # nj rounded down to a multiple of 4
    xorl    %ebx, %ebx              # i = 0

.Lphase1_row:
    # Clear the current tmp row.
    xorl    %eax, %eax
    vxorpd  %ymm2, %ymm2, %ymm2

.Lphase1_zero_vector:
    cmpq    %r9, %rax
    jge     .Lphase1_zero_tail
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lphase1_zero_vector

.Lphase1_zero_tail:
    cmpq    %rsi, %rax
    jge     .Lphase1_k_setup
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lphase1_zero_tail

.Lphase1_k_setup:
    xorl    %ebp, %ebp              # k = 0
    movq    %r10, %r15              # Current B row

.Lphase1_k_test:
    cmpq    %rdx, %rbp
    jge     .Lphase1_next_row

    # ymm2 = broadcast(alpha * A[i][k])
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xorl    %eax, %eax              # j = 0

.Lphase1_vector:
    cmpq    %r9, %rax
    jge     .Lphase1_tail
    vmovupd (%r15,%rax,8), %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lphase1_vector

.Lphase1_tail:
    cmpq    %rsi, %rax
    jge     .Lphase1_next_k
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r13,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .Lphase1_tail

.Lphase1_next_k:
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15     # Next B row
    jmp     .Lphase1_k_test

.Lphase1_next_row:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     # Next tmp row
    leaq    (%r14,%rdx,8), %r14     # Next A row
    cmpq    %rdi, %rbx
    jl      .Lphase1_row

    # Phase 2: D = beta * D + tmp * C.
    movq    %r8, %r13               # Current tmp row
    movq    %r12, %r14              # Current D row
    movq    %rcx, %r9
    andq    $-4, %r9                # nl rounded down to a multiple of 4
    vbroadcastsd %xmm1, %ymm3       # Broadcast beta
    xorl    %ebx, %ebx              # i = 0

.Lphase2_row:
    # Scale the current D row by beta.
    xorl    %eax, %eax

.Lphase2_scale_vector:
    cmpq    %r9, %rax
    jge     .Lphase2_scale_tail
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lphase2_scale_vector

.Lphase2_scale_tail:
    cmpq    %rcx, %rax
    jge     .Lphase2_j_setup
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lphase2_scale_tail

.Lphase2_j_setup:
    xorl    %ebp, %ebp              # j = 0
    movq    %r11, %r15              # Current C row

.Lphase2_j_test:
    cmpq    %rsi, %rbp
    jge     .Lphase2_next_row

    vbroadcastsd (%r13,%rbp,8), %ymm2
    xorl    %eax, %eax              # l = 0

.Lphase2_vector:
    cmpq    %r9, %rax
    jge     .Lphase2_tail
    vmovupd (%r15,%rax,8), %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lphase2_vector

.Lphase2_tail:
    cmpq    %rcx, %rax
    jge     .Lphase2_next_j
    vmovsd  (%r15,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r14,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)
    incq    %rax
    jmp     .Lphase2_tail

.Lphase2_next_j:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15     # Next C row
    jmp     .Lphase2_j_test

.Lphase2_next_row:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13     # Next tmp row
    leaq    (%r14,%rcx,8), %r14     # Next D row
    cmpq    %rdi, %rbx
    jl      .Lphase2_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
