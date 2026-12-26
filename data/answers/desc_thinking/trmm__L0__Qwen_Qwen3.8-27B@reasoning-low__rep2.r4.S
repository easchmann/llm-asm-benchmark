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

    mov    %rdi, %r12            # m
    mov    %rsi, %r13            # n
    mov    %rdx, %r14            # A
    mov    %rcx, %r15            # B
    movq   %xmm0, (%rsp)         # store alpha
    vbroadcastsd (%rsp), %ymm3   # ymm3 = alpha broadcast to 4 lanes

    # rbp = (n & ~3) * 8: byte offset marking end of vector part per row
    mov    %r13, %rax
    and    $-4, %rax
    shl    $3, %rax
    mov    %rax, %rbp

    xor    %r8, %r8              # i = 0

.Li:
    cmp    %r8, %r12
    jge    .Ldone

    # r11 = B + i*n*8
    mov    %r13, %rax
    imul   %r8, %rax
    shl    $3, %rax
    lea    (%r15, %rax), %r11

    xor    %r10, %r10            # j_byte = 0

.Lvec:
    cmp    %r10, %rbp
    jge    .Lscal

    vmovupd (%r11, %r10), %ymm0
    lea    1(%r8), %r9           # k = i + 1

.Lk:
    cmp    %r9, %r12
    jge    .Lk_end

    # ymm1 = broadcast(A[k*m + i])
    mov    %r12, %rax
    imul   %r9, %rax
    add    %r8, %rax
    shl    $3, %rax
    vbroadcastsd (%r14, %rax), %ymm1

    # ymm2 = ymm1 * B[k*n + j_block] (4 elements)
    mov    %r13, %rax
    imul   %r9, %rax
    shl    $3, %rax
    add    %r10, %rax
    vmulpd (%r15, %rax), %ymm1, %ymm2

    vaddpd %ymm0, %ymm2, %ymm0
    inc    %r9
    jmp    .Lk

.Lk_end:
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r11, %r10)
    add    $32, %r10
    jmp    .Lvec

.Lscal:
    mov    %r13, %rax
    and    $3, %rax
    mov    %rax, %rcx
    mov    %rbp, %r10

.Lscal_j:
    test   %rcx, %rcx
    jz     .Lnext_i

    movsd  (%r11, %r10), %xmm0
    lea    1(%r8), %r9

.Lscal_k:
    cmp    %r9, %r12
    jge    .Lscal_k_end

    # xmm1 = A[k*m + i]
    mov    %r12, %rax
    imul   %r9, %rax
    add    %r8, %rax
    shl    $3, %rax
    movsd  (%r14, %rax), %xmm1

    # xmm1 = xmm1 * B[k*n + j]
    mov    %r13, %rax
    imul   %r9, %rax
    shl    $3, %rax
    add    %r10, %rax
    mulsd  (%r15, %rax), %xmm1

    addsd  %xmm1, %xmm0
    inc    %r9
    jmp    .Lscal_k

.Lscal_k_end:
    mulsd  (%rsp), %xmm0
    movsd  %xmm0, (%r11, %r10)
    add    $8, %r10
    dec    %rcx
    jmp    .Lscal_j

.Lnext_i:
    inc    %r8
    jmp    .Li

.Ldone:
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    ret

.size trmm, .-trmm
