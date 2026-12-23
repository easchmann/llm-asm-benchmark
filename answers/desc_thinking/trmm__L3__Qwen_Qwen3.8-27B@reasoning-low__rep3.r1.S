	.globl trmm
	.type trmm, @function

trmm:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp

    mov    %rdi, %r14         # r14 = m
    mov    %rsi, %r15         # r15 = n
    mov    %rdx, %r12         # r12 = A
    mov    %rcx, %r13         # r13 = B
    # xmm0 = alpha

    # Broadcast alpha into ymm0
    movsd  %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm0

    # Outer loop: for i = 0 to m-1
    xor    %r8, %r8
.Li_loop:
    cmp    %r14, %r8
    jae    .Ldone

    # rbx = &B[i][0]
    mov    %r15, %rax
    imul   %r8, %rax
    lea    (%r13, %rax, 8), %rbx

    # k loop: for k = i+1 to m-1
    lea    1(%r8), %rcx
.Lk_loop:
    cmp    %r14, %rcx
    jae    .Lscale_row

    # a_val = A[k*m + i]
    mov    %r14, %rax
    imul   %rcx, %rax
    add    %r8, %rax
    movsd  (%r12, %rax, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # r9 = &B[k][0]
    mov    %r15, %rax
    imul   %rcx, %rax
    lea    (%r13, %rax, 8), %r9

    # j loop: accumulate B[i][j] += a_val * B[k][j]
    xor    %r10, %r10
    mov    %rbx, %r11         # r11 = &B[i][0], advances with j
.Lj_loop:
    mov    %r15, %rax
    sub    %r10, %rax
    cmp    $8, %rax
    jae    .Lj_vec

    # Scalar tail
    cmp    %r15, %r10
    jae    .Lk_next
    movsd  (%r9), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  (%r11), %xmm2
    movsd  %xmm2, (%r11)
    add    $8, %r9
    add    $8, %r11
    inc    %r10
    jmp    .Lj_loop

.Lj_vec:
    vmovupd (%r11), %ymm2
    vmulpd  (%r9), %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11)
    add    $64, %r9
    add    $64, %r11
    add    $8, %r10
    jmp    .Lj_loop

.Lk_next:
    inc    %rcx
    jmp    .Lk_loop

    # Scale row i by alpha: B[i][j] *= alpha
.Lscale_row:
    xor    %r10, %r10
.Lscale_loop:
    mov    %r15, %rax
    sub    %r10, %rax
    cmp    $8, %rax
    jae    .Lscale_vec
    cmp    %r15, %r10
    jae    .Li_next
    movsd  (%rbx), %xmm2
    mulsd  %xmm0, %xmm2
    movsd  %xmm2, (%rbx)
    add    $8, %rbx
    inc    %r10
    jmp    .Lscale_loop
.Lscale_vec:
    vmovupd (%rbx), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm2
    vmovupd %ymm2, (%rbx)
    add    $64, %rbx
    add    $8, %r10
    jmp    .Lscale_loop

.Li_next:
    inc    %r8
    jmp    .Li_loop

.Ldone:
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
