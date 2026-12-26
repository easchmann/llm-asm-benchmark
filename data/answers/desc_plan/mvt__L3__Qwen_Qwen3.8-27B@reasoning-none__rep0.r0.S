    .text
    .globl mvt
    .p2align 4

mvt:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $32, %rsp

    mov    %rdi, %r10
    mov    %rsi, %r12
    mov    %rdx, %r13
    mov    %rcx, %r14
    mov    %r8,  %r15
    mov    %r9,  %rbx

    # Part 1
    xor    %r11d, %r11d

.Lp1_out:
    cmp    %r10, %r11
    jge    .Lp1_end

    vpxor  %ymm0, %ymm0, %ymm0
    xor    %edx, %edx

.Lp1_in:
    cmp    %r10, %rdx
    jge    .Lp1_red

    mov    %r10, %rcx
    sub    %rdx, %rcx
    cmp    $4, %rcx
    jl     .Lp1_sca

    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    lea    (%rbx, %r8, 8), %rcx
    lea    (%r14, %rdx, 8), %rdi

    vmovupd (%rcx), %ymm1
    vmovupd (%rdi), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0

    add    $4, %edx
    jmp    .Lp1_in

.Lp1_sca:
    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    movsd  (%rbx, %r8, 8), %xmm1
    movsd  (%r14, %rdx, 8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    inc    %edx
    jmp    .Lp1_in

.Lp1_red:
    # Store ymm0 to stack and sum 4 doubles
    vmovapd %ymm0, 16(%rsp)
    movsd  16(%rsp), %xmm0
    addsd  24(%rsp), %xmm0
    addsd  32(%rsp), %xmm0
    addsd  40(%rsp), %xmm0
    addsd  (%r12, %r11, 8), %xmm0
    movsd  %xmm0, (%r12, %r11, 8)

    inc    %r11
    jmp    .Lp1_out

.Lp1_end:
    xor    %r11d, %r11d

.Lp2_out:
    cmp    %r10, %r11
    jge    .Lp2_end

    vmovsd (%r15, %r11, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    xor    %edx, %edx

.Lp2_in:
    cmp    %r10, %rdx
    jge    .Lp2_next

    mov    %r10, %rcx
    sub    %rdx, %rcx
    cmp    $4, %rcx
    jl     .Lp2_sca

    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    lea    (%rbx, %r8, 8), %rcx
    lea    (%r13, %rdx, 8), %rdi

    vmovupd (%rcx), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)

    add    $4, %edx
    jmp    .Lp2_in

.Lp2_sca:
    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    movsd  (%rbx, %r8, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    addsd  (%r13, %rdx, 8), %xmm1
    movsd  %xmm1, (%r13, %rdx, 8)
    inc    %edx
    jmp    .Lp2_in

.Lp2_next:
    inc    %r11
    jmp    .Lp2_out

.Lp2_end:
    add    $32, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
