	.globl trmm
	.type trmm, @function

trmm:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp          # 48 (pushes) + 16 = 64, 16-byte aligned

    mov    %rdi, %rax         # rax = m
    mov    %rsi, %rbx         # rbx = n
    mov    %rdx, %r12         # r12 = A
    mov    %rcx, %r13         # r13 = B

    # Broadcast alpha into ymm0
    movsd  %xmm0, (%rsp)
    vbroadcastsd (%rsp), %ymm0

    # Outer loop: for i = 0 to m-1
    xor    %r14, %r14         # i = 0
.Li_loop:
    cmp    %rax, %r14
    jae    .Ldone

    # k loop: for k = i+1 to m-1
    lea    1(%r14), %r15
.Lk_loop:
    cmp    %rax, %r15
    jae    .Lscale_row

    # a_val = A[k*m + i]
    mov    %rax, %r9
    imul   %r15, %r9          # r9 = k * m
    add    %r14, %r9          # r9 = k * m + i
    movsd  (%r12, %r9, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # r10 = &B[i*n]  (row i of B)
    mov    %rbx, %r9
    imul   %r14, %r9
    lea    (%r13, %r9, 8), %r10

    # r11 = &B[k*n]  (row k of B)
    mov    %rbx, %r9
    imul   %r15, %r9
    lea    (%r13, %r9, 8), %r11

    # j loop: accumulate B[i,j] += a_val * B[k,j] for j = 0..n-1
    xor    %r8, %r8
.Lj_loop:
    mov    %rbx, %r9
    sub    %r8, %r9           # r9 = n - j
    cmp    $8, %r9
    jae    .Lj_vec

    # Scalar tail
    cmp    %rbx, %r8
    jae    .Lk_next
    movsd  (%r11), %xmm4
    mulsd  %xmm1, %xmm4
    addsd  (%r10), %xmm4
    movsd  %xmm4, (%r10)
    add    $8, %r10
    add    $8, %r11
    inc    %r8
    jmp    .Lj_loop

.Lj_vec:
    vmovupd (%r10), %ymm2
    vmulpd  (%r11), %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    add    $8, %r8
    add    $64, %r10
    add    $64, %r11
    jmp    .Lj_loop

.Lk_next:
    inc    %r15
    jmp    .Lk_loop

    # Scale row i by alpha: B[i,j] *= alpha
.Lscale_row:
    mov    %rbx, %r9
    imul   %r14, %r9
    lea    (%r13, %r9, 8), %r10
    xor    %r8, %r8
.Lscale_loop:
    mov    %rbx, %r9
    sub    %r8, %r9
    cmp    $8, %r9
    jae    .Lscale_vec
    cmp    %rbx, %r8
    jae    .Li_next
    movsd  (%r10), %xmm2
    mulsd  %xmm0, %xmm2
    movsd  %xmm2, (%r10)
    add    $8, %r10
    inc    %r8
    jmp    .Lscale_loop
.Lscale_vec:
    vmovupd (%r10), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm2
    vmovupd %ymm2, (%r10)
    add    $8, %r8
    add    $64, %r10
    jmp    .Lscale_loop

.Li_next:
    inc    %r14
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
