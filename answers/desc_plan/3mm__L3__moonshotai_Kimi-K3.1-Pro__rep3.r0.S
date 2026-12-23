    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12              # ni
    movq    %rsi, %r13              # nj
    movq    %rdx, %r14              # nk
    movq    %rcx, %r15              # nl
    movq    %r8,  %rbx              # nm
    movq    %r9,  -48(%rbp)         # E

    # E = A * B
    movq    -48(%rbp), %rdi         # current E row
    movq    16(%rbp), %rsi          # current A element
    movq    24(%rbp), %r8           # B base
    movq    %r13, %rdx
    shlq    $3, %rdx                # nj * sizeof(double)
    movq    %rdx, %rax
    andq    $-32, %rax              # vector byte limit
    movq    %r12, %r10              # ni rows

.L_e_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %ecx, %ecx

.L_e_zero_vector:
    cmpq    %rax, %rcx
    jae     .L_e_zero_scalar
    vmovupd %ymm0, (%rdi,%rcx)
    addq    $32, %rcx
    jmp     .L_e_zero_vector

.L_e_zero_scalar:
    cmpq    %rdx, %rcx
    jae     .L_e_zero_done
    vmovsd  %xmm0, (%rdi,%rcx)
    addq    $8, %rcx
    jmp     .L_e_zero_scalar

.L_e_zero_done:
    movq    %r8, %r9                # current B row
    movq    %r14, %r11              # nk reductions

.L_e_reduce:
    vbroadcastsd (%rsi), %ymm1
    xorl    %ecx, %ecx

.L_e_update_vector:
    cmpq    %rax, %rcx
    jae     .L_e_update_scalar
    vmovupd (%rdi,%rcx), %ymm0
    vmulpd  (%r9,%rcx), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx)
    addq    $32, %rcx
    jmp     .L_e_update_vector

.L_e_update_scalar:
    cmpq    %rdx, %rcx
    jae     .L_e_reduce_done
    vmovsd  (%rdi,%rcx), %xmm0
    vmulsd  (%r9,%rcx), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rcx)
    addq    $8, %rcx
    jmp     .L_e_update_scalar

.L_e_reduce_done:
    addq    $8, %rsi
    addq    %rdx, %r9
    decq    %r11
    jnz     .L_e_reduce

    addq    %rdx, %rdi
    decq    %r10
    jnz     .L_e_row

    # F = C * D
    movq    32(%rbp), %rdi          # current F row
    movq    40(%rbp), %rsi          # current C element
    movq    48(%rbp), %r8           # D base
    movq    %r15, %rdx
    shlq    $3, %rdx                # nl * sizeof(double)
    movq    %rdx, %rax
    andq    $-32, %rax
    movq    %r13, %r10              # nj rows

.L_f_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %ecx, %ecx

.L_f_zero_vector:
    cmpq    %rax, %rcx
    jae     .L_f_zero_scalar
    vmovupd %ymm0, (%rdi,%rcx)
    addq    $32, %rcx
    jmp     .L_f_zero_vector

.L_f_zero_scalar:
    cmpq    %rdx, %rcx
    jae     .L_f_zero_done
    vmovsd  %xmm0, (%rdi,%rcx)
    addq    $8, %rcx
    jmp     .L_f_zero_scalar

.L_f_zero_done:
    movq    %r8, %r9                # current D row
    movq    %rbx, %r11              # nm reductions

.L_f_reduce:
    vbroadcastsd (%rsi), %ymm1
    xorl    %ecx, %ecx

.L_f_update_vector:
    cmpq    %rax, %rcx
    jae     .L_f_update_scalar
    vmovupd (%rdi,%rcx), %ymm0
    vmulpd  (%r9,%rcx), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx)
    addq    $32, %rcx
    jmp     .L_f_update_vector

.L_f_update_scalar:
    cmpq    %rdx, %rcx
    jae     .L_f_reduce_done
    vmovsd  (%rdi,%rcx), %xmm0
    vmulsd  (%r9,%rcx), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rcx)
    addq    $8, %rcx
    jmp     .L_f_update_scalar

.L_f_reduce_done:
    addq    $8, %rsi
    addq    %rdx, %r9
    decq    %r11
    jnz     .L_f_reduce

    addq    %rdx, %rdi
    decq    %r10
    jnz     .L_f_row

    # G = E * F
    movq    56(%rbp), %rdi          # current G row
    movq    -48(%rbp), %rsi         # current E element
    movq    32(%rbp), %r8           # F base
    movq    %r15, %rdx
    shlq    $3, %rdx                # nl * sizeof(double)
    movq    %rdx, %rax
    andq    $-32, %rax
    movq    %r12, %r10              # ni rows

.L_g_row:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %ecx, %ecx

.L_g_zero_vector:
    cmpq    %rax, %rcx
    jae     .L_g_zero_scalar
    vmovupd %ymm0, (%rdi,%rcx)
    addq    $32, %rcx
    jmp     .L_g_zero_vector

.L_g_zero_scalar:
    cmpq    %rdx, %rcx
    jae     .L_g_zero_done
    vmovsd  %xmm0, (%rdi,%rcx)
    addq    $8, %rcx
    jmp     .L_g_zero_scalar

.L_g_zero_done:
    movq    %r8, %r9                # current F row
    movq    %r13, %r11              # nj reductions

.L_g_reduce:
    vbroadcastsd (%rsi), %ymm1
    xorl    %ecx, %ecx

.L_g_update_vector:
    cmpq    %rax, %rcx
    jae     .L_g_update_scalar
    vmovupd (%rdi,%rcx), %ymm0
    vmulpd  (%r9,%rcx), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx)
    addq    $32, %rcx
    jmp     .L_g_update_vector

.L_g_update_scalar:
    cmpq    %rdx, %rcx
    jae     .L_g_reduce_done
    vmovsd  (%rdi,%rcx), %xmm0
    vmulsd  (%r9,%rcx), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rcx)
    addq    $8, %rcx
    jmp     .L_g_update_scalar

.L_g_reduce_done:
    addq    $8, %rsi
    addq    %rdx, %r9
    decq    %r11
    jnz     .L_g_reduce

    addq    %rdx, %rdi
    decq    %r10
    jnz     .L_g_row

    vzeroupper

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
