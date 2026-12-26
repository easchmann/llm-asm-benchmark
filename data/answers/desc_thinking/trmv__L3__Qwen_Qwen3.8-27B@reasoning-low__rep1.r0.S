    .text
    .globl trmv
    .type trmv, @function

trmv:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12         # r12 = n
    mov    %rsi, %r13         # r13 = L (current row pointer)
    mov    %rdx, %r14         # r14 = x
    mov    %rcx, %r15         # r15 = y

    # stride = n * 8 (bytes per row)
    mov    %r12, %rax
    shl    $3, %rax
    mov    %rax, %rbx

    xor    %rax, %rax         # i = 0

.L_outer:
    # r13 points to L[i*n] (start of row i)
    # Compute dot product of row i (length i+1) with x[0..i]

    mov    %rax, %r8
    inc    %r8                # r8 = len = i + 1

    mov    %r13, %r9         # r9 = L row pointer
    mov    %r14, %r10        # r10 = x pointer (always x[0])

    vpxor  %ymm0, %ymm0, %ymm0
    vpxor  %ymm1, %ymm1, %ymm1

    # Process 8 doubles per iteration
.L_loop8:
    cmp    $8, %r8
    jl     .L_loop4
    vmovupd (%r9), %ymm2
    vmulpd  (%r10), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add    $32, %r9
    add    $32, %r10
    sub    $4, %r8

    vmovupd (%r9), %ymm2
    vmulpd  (%r10), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add    $32, %r9
    add    $32, %r10
    sub    $4, %r8
    jmp    .L_loop8

    # Process 4 doubles
.L_loop4:
    cmp    $4, %r8
    jl     .L_tail
    vmovupd (%r9), %ymm2
    vmulpd  (%r10), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add    $32, %r9
    add    $32, %r10
    sub    $4, %r8
    jmp    .L_tail

    # Scalar tail: 0-3 remaining elements
.L_tail:
    xorps  %xmm3, %xmm3
    test   %r8, %r8
    jz     .L_combine
.L_tail_loop:
    movsd  (%r9), %xmm2
    mulsd  (%r10), %xmm2
    addsd  %xmm2, %xmm3
    add    $8, %r9
    add    $8, %r10
    dec    %r8
    jnz    .L_tail_loop

    # Combine: add scalar tail into element 0 of ymm0
.L_combine:
    addsd  %xmm3, %xmm0

    # Horizontal sum of ymm0 + ymm1 (8 doubles total)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd   %xmm0, %xmm2, %xmm2        # xmm2 = [e0+e2, e1+e3]
    vextractf128 $1, %ymm1, %xmm3
    vaddpd   %xmm1, %xmm3, %xmm3        # xmm3 = [f0+f2, f1+f3]
    vaddpd   %xmm2, %xmm3, %xmm2        # xmm2 = [sum_lo, sum_hi]
    vshufpd  $5, %xmm2, %xmm3           # xmm3 = [sum_hi, sum_lo]
    vaddsd   %xmm2, %xmm3, %xmm2        # xmm2[0] = total

    # Store to y[i]
    movsd  %xmm2, (%r15, %rax, 8)

    # Advance to next row
    add    %rbx, %r13
    inc    %rax
    cmp    %r12, %rax
    jl     .L_outer

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size trmv, .-trmv
