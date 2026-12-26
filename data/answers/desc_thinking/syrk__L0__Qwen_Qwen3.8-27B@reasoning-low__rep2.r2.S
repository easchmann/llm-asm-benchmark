    .text
    .globl syrk
    .type syrk, @function

syrk:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r11
    sub    $32, %rsp

    # System V ABI:
    # RDI = n, RSI = m, XMM0 = alpha, XMM1 = beta, RDX = C, RCX = A

    mov    %rdi, %r12          # r12 = n
    mov    %rsi, %r13          # r13 = m
    mov    %rdx, %r14          # r14 = C
    mov    %rcx, %r15          # r15 = A
    movsd  %xmm0, 0(%rsp)     # [rsp+0] = alpha
    movsd  %xmm1, 8(%rsp)     # [rsp+8] = beta

    # r11 = m * 8 (A row stride in bytes)
    mov    %r13, %r11
    shl    $3, %r11

    # rbx = n * 8 (C row stride in bytes)
    mov    %r12, %rbx
    shl    $3, %rbx

    xor    %rax, %rax          # i = 0
.Louter:
    cmp    %r12, %rax
    jge    .Ldone

    # rcx = &A[i*m] = A + i * (m*8)
    mov    %rax, %rcx
    imul   %r11, %rcx
    add    %r15, %rcx

    xor    %rdx, %rdx          # j = 0
.Linner:
    cmp    %rax, %rdx
    jg     .Linner_done

    # r8 = &A[j*m] = A + j * (m*8)
    mov    %rdx, %r8
    imul   %r11, %r8
    add    %r15, %r8

    # --- Dot product: dot = sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k] ---
    vxorps %ymm0, %ymm0, %ymm0
    mov    %rcx, %r10           # r10 = ptr into A row i
    mov    %r13, %r9            # r9 = m
    shr    $2, %r9              # r9 = m/4

.Ldot_vec:
    test   %r9, %r9
    jz     .Ldot_scalar
    vmovupd (%r10), %ymm1
    vmovupd (%r8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add    $32, %r10
    add    $32, %r8
    dec    %r9
    jmp    .Ldot_vec

.Ldot_scalar:
    mov    %r13, %r9
    and    $3, %r9              # r9 = m % 4
.Ldot_scalar_loop:
    test   %r9, %r9
    jz     .Ldot_finished
    movsd  (%r10), %xmm1
    mulsd  (%r8), %xmm1
    addsd  %xmm1, %xmm0
    add    $8, %r10
    add    $8, %r8
    dec    %r9
    jmp    .Ldot_scalar_loop

.Ldot_finished:
    # Horizontal sum of ymm0 = [d0, d1, d2, d3]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd     %xmm1, %xmm0, %xmm0
    vshufpd    $1, %xmm0, %xmm0, %xmm1
    vaddpd     %xmm1, %xmm0, %xmm0

    # --- Update C[i*n+j] = beta * C[i*n+j] + alpha * dot ---
    mov    %rax, %r9
    imul   %rbx, %r9            # r9 = i * n * 8
    lea    (%r9, %rdx, 8), %r9  # r9 = i*n*8 + j*8
    add    %r14, %r9            # r9 = &C[i*n+j]

    movsd  (%r9), %xmm1
    movsd  8(%rsp), %xmm2       # beta
    mulsd  %xmm2, %xmm1         # xmm1 = C[i*n+j] * beta
    movsd  0(%rsp), %xmm2       # alpha
    mulsd  %xmm2, %xmm0         # xmm0 = dot * alpha
    addsd  %xmm0, %xmm1         # xmm1 = C*beta + alpha*dot
    movsd  %xmm1, (%r9)

    inc    %rdx
    jmp    .Linner

.Linner_done:
    inc    %rax
    jmp    .Louter

.Ldone:
    add    $32, %rsp
    pop    %r11
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size syrk, .-syrk
