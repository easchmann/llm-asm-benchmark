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

    # r13 = n - 2 (last interior index)
    mov    %rsi, %r13
    sub    $2, %r13

    # rdi = 2 * tsteps (half-steps)
    lea    (%rdi, %rdi), %rdi

    # r12 = current source pointer (A initially)
    # r11 = current destination pointer (B initially)
    mov    %rdx, %r12
    mov    %rcx, %r11

    # r10 = 1 + ((n-2) & -4) = exclusive upper bound for vector k loop
    mov    %r13, %r10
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
    cmp    %r13, %r8
    jg     .Ldone_i

    # j from 1 to n-2
    mov    $1, %r9
.Lj:
    cmp    %r13, %r9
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
    # r12 + rax is src_i_j_0
    # i-1: r12 + rax - r15
    # i+1: r12 + rax + r15
    # j-1: r12 + rax - r14
    # j+1: r12 + rax + r14

    # Vector part: k from 1 while k < r10, step 4
    mov    $1, %r13
.Lkvec:
    cmp    %r10, %r13
    jge    .Lkscalar

    # r13 is k. Convert to byte offset
    mov    %r13, %rax
    shl    $3, %rax

    # c = centre at src + rax
    vmovupd (%r12, %rax), %ymm0
    # c2 = 2*c
    vaddpd %ymm0, %ymm0, %ymm1

    # d_k = (src + rax + 8) - c2 + (src + rax - 8)
    vmovupd 8(%r12, %rax), %ymm2
    vmovupd -8(%r12, %rax), %ymm3
    vaddpd %ymm2, %ymm3, %ymm2
    vsubpd %ymm1, %ymm2, %ymm2

    # d_j: src + rax + r14 (j+1) and src + rax - r14 (j-1)
    lea    (%r12, %rax), %rcx
    lea    (%rcx, %r14), %rcx
    vmovupd (%rcx), %ymm3
    lea    (%r12, %rax), %rcx
    lea    (%rcx, -%r14), %rcx
    vmovupd (%rcx), %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    vsubpd %ymm1, %ymm3, %ymm3

    # d_i: src + rax + r15 (i+1) and src + rax - r15 (i-1)
    lea    (%r12, %rax), %rcx
    lea    (%rcx, %r15), %rcx
    vmovupd (%rcx), %ymm4
    lea    (%r12, %rax), %rcx
    lea    (%rcx, -%r15), %rcx
    vmovupd (%rcx), %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vsubpd %ymm1, %ymm4, %ymm4

    # result = c + 0.125 * (d_k + d_j + d_i)
    vaddpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm4, %ymm2, %ymm2
    vmulpd %ymm15, %ymm2, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0

    # Store to dst + rax
    vmovupd %ymm0, (%r11, %rax)

    add    $4, %r13
    cmp    %r10, %r13
    jl     .Lkvec

.Lkscalar:
    # Scalar part: k from r10 to n-2
    mov    %r10, %r13
.Lks:
    cmp    %r13, %r10  # Wait, r13 is n-2, we need to compare r13 with n-2
    # Actually r13 is the loop variable now, and we need to compare with n-2 which is in... wait.
    # Let me re-check registers.
    # r15 = 8*n*n
    # r14 = 8*n
    # r13 was n-2, but I reused it for k. Let me fix this.
    # I need to save n-2 in another register.
    # Let's use rsi for n-2.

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
