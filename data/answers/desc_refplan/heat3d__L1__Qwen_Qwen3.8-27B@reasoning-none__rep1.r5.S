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

    # tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx

    # r15 = 8 * n * n (bytes per i-plane)
    mov    %rsi, %r15
    mov    %rsi, %r14
    imul   %r14, %r15
    shl    $3, %r15

    # r14 = 8 * n (bytes per j-line)
    mov    %rsi, %r14
    shl    $3, %r14

    # rsi = n - 2 (last interior index)
    mov    %rsi, %rsi
    sub    $2, %rsi

    # rdi = 2 * tsteps (half-steps)
    lea    (%rdi, %rdi), %rdi

    # r12 = current source pointer (A initially)
    # r11 = current destination pointer (B initially)
    mov    %rdx, %r12
    mov    %rcx, %r11

    # r10 = 1 + ((n-2) & -4) = exclusive upper bound for vector k loop
    mov    %rsi, %r10
    and    $-4, %r10
    add    $1, %r10

    # Load 0.125 into ymm15
    movabs $0x3FB0000000000000, %rax
    vmovq  %rax, %xmm15
    vshufpd $0, %xmm15, %xmm15, %ymm15

.Lhalf:
    test   %rdi, %rdi
    jz     .Ldone

    # i from 1 to n-2
    mov    $1, %r8
.Li:
    cmp    %rsi, %r8
    jg     .Ldone_i

    # j from 1 to n-2
    mov    $1, %r9
.Lj:
    cmp    %rsi, %r9
    jg     .Ldone_j

    # Compute byte offset for (i, j, 0)
    # offset = i * (8*n*n) + j * (8*n)
    mov    %r8, %rax
    imul   %r15, %rax
    mov    %r9, %rbx
    imul   %r14, %rbx
    add    %rbx, %rax

    # Source line pointer (i, j, 0) in rax
    # Destination line pointer (i, j, 0) in rbx
    lea    (%r12, %rax), %rax
    lea    (%r11, %rax), %rbx

    # Pointers to adjacent lines (source):
    # i-1: rax - r15
    # i+1: rax + r15
    # j-1: rax - r14
    # j+1: rax + r14

    # Vector part: k from 1 while k < r10, step 4
    mov    $1, %r13
.Lkvec:
    cmp    %r10, %r13
    jge    .Lkscalar

    # r13 is k. Convert to byte offset
    mov    %r13, %rcx
    shl    $3, %rcx

    # c = centre at src + rcx
    vmovupd (%rax, %rcx), %ymm0
    # c2 = 2*c
    vaddpd %ymm0, %ymm0, %ymm1

    # d_k = (src + rcx + 8) - c2 + (src + rcx - 8)
    vmovupd 8(%rax, %rcx), %ymm2
    vmovupd -8(%rax, %rcx), %ymm3
    vaddpd %ymm2, %ymm3, %ymm2
    vsubpd %ymm1, %ymm2, %ymm2

    # d_j: src + rcx + r14 (j+1) and src + rcx - r14 (j-1)
    lea    (%rax, %rcx), %rdx
    lea    (%rdx, %r14), %rdx
    vmovupd (%rdx), %ymm3
    lea    (%rax, %rcx), %rdx
    lea    (%rdx, -%r14), %rdx
    vmovupd (%rdx), %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    vsubpd %ymm1, %ymm3, %ymm3

    # d_i: src + rcx + r15 (i+1) and src + rcx - r15 (i-1)
    lea    (%rax, %rcx), %rdx
    lea    (%rdx, %r15), %rdx
    vmovupd (%rdx), %ymm4
    lea    (%rax, %rcx), %rdx
    lea    (%rdx, -%r15), %rdx
    vmovupd (%rdx), %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vsubpd %ymm1, %ymm4, %ymm4

    # result = c + 0.125 * (d_k + d_j + d_i)
    vaddpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm4, %ymm2, %ymm2
    vmulpd %ymm15, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0

    # Store to dst + rcx
    vmovupd %ymm0, (%rbx, %rcx)

    add    $4, %r13
    cmp    %r10, %r13
    jl     .Lkvec

.Lkscalar:
    # Scalar part: k from r10 to n-2
    mov    %r10, %r13
.Lks:
    cmp    %rsi, %r13
    jg     .Ldone_k

    # r13 is k. Convert to byte offset
    mov    %r13, %rcx
    shl    $3, %rcx

    # c = centre at src + rcx
    vmovupd (%rax, %rcx), %ymm0
    # c2 = 2*c
    vaddpd %ymm0, %ymm0, %ymm1

    # d_k = (src + rcx + 8) - c2 + (src + rcx - 8)
    vmovupd 8(%rax, %rcx), %ymm2
    vmovupd -8(%rax, %rcx), %ymm3
    vaddpd %ymm2, %ymm3, %ymm2
    vsubpd %ymm1, %ymm2, %ymm2

    # d_j: src + rcx + r14 (j+1) and src + rcx - r14 (j-1)
    lea    (%rax, %rcx), %rdx
    lea    (%rdx, %r14), %rdx
    vmovupd (%rdx), %ymm3
    lea    (%rax, %rcx), %rdx
    lea    (%rdx, -%r14), %rdx
    vmovupd (%rdx), %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    vsubpd %ymm1, %ymm3, %ymm3

    # d_i: src + rcx + r15 (i+1) and src + rcx - r15 (i-1)
    lea    (%rax, %rcx), %rdx
    lea    (%rdx, %r15), %rdx
    vmovupd (%rdx), %ymm4
    lea    (%rax, %rcx), %rdx
    lea    (%rdx, -%r15), %rdx
    vmovupd (%rdx), %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vsubpd %ymm1, %ymm4, %ymm4

    # result = c + 0.125 * (d_k + d_j + d_i)
    vaddpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm4, %ymm2, %ymm2
    vmulpd %ymm15, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0

    # Store to dst + rcx
    vmovupd %ymm0, (%rbx, %rcx)

    add    $1, %r13
    cmp    %rsi, %r13
    jle    .Lks

.Ldone_k:
    # Next j
    add    $1, %r9
    cmp    %rsi, %r9
    jle    .Lj

.Ldone_j:
    # Next i
    add    $1, %r8
    cmp    %rsi, %r8
    jle    .Li

.Ldone_i:
    # Swap source and destination pointers
    xchg   %r12, %r11
    # Decrement half-steps counter
    dec    %rdi
    jmp    .Lhalf

.Ldone:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

.size heat3d, .-heat3d
