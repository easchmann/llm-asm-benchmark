.text
.globl heat3d
.type  heat3d, @function

heat3d:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rsi, %r15
    lea    (%rdi, %rdi), %rdi
    mov    %rdx, %r14
    mov    %rcx, %rbp

    mov    %r15, %r12
    shl    $3, %r12
    mov    %r12, %r13
    imul   %r15, %r13

    mov    $0x3FB00000, %eax
    vmovd  %eax, %xmm15
    vshufpd $0, %xmm15, %xmm15, %xmm15

    lea    (%r15, $-2), %r11

.Lhalf:
    mov    $1, %r10
    cmp    %r11, %r10
    jg     .Lhalf_done

.Li:
    mov    %r10, %rax
    imul   %r13, %rax

    mov    $1, %r9
    cmp    %r11, %r9
    jg     .Lnext_i

.Lj:
    mov    %r9, %rbx
    imul   %r12, %rbx
    add    %rax, %rbx

    lea    (%r14, %rbx), %r8
    lea    (%rbp, %rbx), %rbx

    mov    $1, %r11
    lea    (%r15, $-2), %r10_max

.Lk:
    cmp    %r10_max, %r11
    jg     .Lnext_j

    mov    %r11, %r13
    shl    $3, %r13

    movsd  0(%r8, %r13), %xmm0
    movsd  8(%r8, %r13), %xmm5
    movsd  -8(%r8, %r13), %xmm6
    add    %r13, %rax
    movsd  0(%r8, %rax, 1), %xmm1
    sub    %r13, %rax
    add    %r12, %rax
    movsd  0(%r8, %rax, 1), %xmm3
    sub    %r12, %rax
    sub    %r13, %rax
    movsd  0(%r8, %rax, 1), %xmm2

    add    %r13, %rax
    add    %r12, %rax
    add    %r13, %rax
    movsd  0(%r8, %rax, 1), %xmm4

    movsd  %xmm0, %xmm7
    addsd  %xmm7, %xmm7
    addsd  %xmm2, %xmm1
    subsd  %xmm7, %xmm1

    movsd  %xmm0, %xmm7
    addsd  %xmm7, %xmm7
    addsd  %xmm4, %xmm3
    subsd  %xmm7, %xmm3

    movsd  %xmm0, %xmm7
    addsd  %xmm7, %xmm7
    addsd  %xmm6, %xmm5
    subsd  %xmm7, %xmm5

    addsd  %xmm3, %xmm1
    addsd  %xmm5, %xmm1
    mulsd  %xmm15, %xmm1
    addsd  %xmm0, %xmm1

    movsd  %xmm1, (%rbx, %r13)

    add    $1, %r11
    jmp    .Lk

.Lnext_j:
    add    $1, %r9
    cmp    %r11, %r9
    jle    .Lj
    jmp    .Lnext_i

.Lnext_i:
    add    $1, %r10
    cmp    %r11, %r10
    jle    .Li
    jmp    .Lhalf_done

.Lhalf_done:
    xchg   %r14, %rbp
    dec    %rdi
    jnz    .Lhalf

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

.size heat3d, .-heat3d
