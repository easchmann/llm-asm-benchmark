.code64
.globl trmm
.text
.type trmm, @function

trmm:
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp

    mov    %rdi, %r12        # r12 = m
    mov    %rsi, %r13        # r13 = n
    mov    %rdx, %r14        # r14 = A
    mov    %rcx, %r15        # r15 = B

    # Broadcast alpha to ymm3
    movq   %xmm0, (%rsp)
    vbroadcastsd %ymm3, (%rsp)

    # rbp = (n & ~3) * 8  (byte offset of vector part of each row)
    mov    %r13, %rax
    and    $-4, %rax
    shl    $3, %rax
    mov    %rax, %rbp

    xor    %r8, %r8          # i = 0

.Louter:
    cmp    %r8, %r12
    jge    .Lend

    # r11 = B + i * n * 8
    mov    %r13, %rax
    mul    %r8
    shl    $3, %rax
    lea    (%r15, %rax), %r11

    xor    %r10, %r10        # j_byte_offset = 0

.Lj_loop:
    vmovupd (%r11, %r10), %ymm0

    # r9 = r8 + 1 (k = i + 1)
    lea    1(%r8), %r9

.Lk_loop:
    cmp    %r9, %r12
    jge    .Lstore_vec

    # a = A[k*m + i], broadcast to ymm1
    mov    %r12, %rax
    mul    %r9
    add    %r8, %rax
    shl    $3, %rax
    vbroadcastsd %ymm1, (%r14, %rax)

    # offset = k*n*8 + j_byte_offset
    mov    %r13, %rax
    mul    %r9
    shl    $3, %rax
    add    %r10, %rax

    # ymm2 = ymm1 * B[k*n + j_block]
    vmulpd (%r15, %rax), %ymm1, %ymm2
    # ymm0 = ymm0 + ymm2
    vaddpd %ymm0, %ymm2, %ymm0

    inc    %r9
    jmp    .Lk_loop

.Lstore_vec:
    # ymm0 = ymm0 * alpha
    vmulpd %ymm3, %ymm0, %ymm0
    # store
    vmovupd %ymm0, (%r11, %r10)

    add    $32, %r10
    cmp    %r10, %rbp
    jl     .Lj_loop

    # Scalar tail: (n & 3) remaining elements
    mov    %r13, %rax
    and    $3, %rax
    mov    %rax, %rcx
    test   %rcx, %rcx
    jz     .Lnext_i

    mov    %rbp, %r10

.Ltail:
    movsd  (%r11, %r10), %xmm2
    lea    1(%r8), %r9

.Ltail_k:
    cmp    %r9, %r12
    jge    .Ltail_store

    # xmm1 = A[k*m + i]
    mov    %r12, %rax
    mul    %r9
    add    %r8, %rax
    shl    $3, %rax
    movsd  (%r14, %rax), %xmm1

    # xmm0 = B[k*n + j]
    mov    %r13, %rax
    mul    %r9
    shl    $3, %rax
    add    %r10, %rax
    movsd  (%r15, %rax), %xmm0

    # xmm0 = xmm1 * xmm0
    vmulpd %xmm0, %xmm1, %xmm0
    # xmm2 = xmm2 + xmm0
    vaddpd %xmm2, %xmm0, %xmm2

    inc    %r9
    jmp    .Ltail_k

.Ltail_store:
    # xmm2 = xmm2 * alpha
    movsd  (%rsp), %xmm0
    vmulpd %xmm0, %xmm2, %xmm2
    movsd  %xmm2, (%r11, %r10)

    add    $8, %r10
    dec    %rcx
    jnz    .Ltail

.Lnext_i:
    inc    %r8
    jmp    .Louter

.Lend:
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    ret

.size trmm, .-trmm
