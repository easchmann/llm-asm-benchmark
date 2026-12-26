    .section .rodata
    .align 8
.Lc0125:
    .double 0.125

    .section .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov    %rdi, %r15       # r15 = tsteps
    mov    %rsi, %r14       # r14 = n
    mov    %rdx, %r13       # r13 = A
    mov    %rcx, %r12       # r12 = B

    mov    %r14, %rax
    imul   %rax, %rax       # rax = n*n
    mov    %rax, %rbx       # rbx = n2

.Ltsteps:
    # ===== Phase 1: A -> B (src=r13, dst=r12) =====
    mov    $1, %r10         # i = 1
.Li1:
    mov    $1, %r11         # j = 1
.Lj1:
    # base = (i*n2 + j*n)  [element offset to (i,j,0)]
    mov    %r10, %rax
    imul   %rbx, %rax
    mov    %r11, %rcx
    imul   %r14, %rcx
    add    %rcx, %rax
    shl    $3, %rax         # byte offset to (i,j,0)

    lea    (%r13, %rax, 1), %rdx   # rdx = &A[i][j][0]
    lea    (%r12, %rax, 1), %rcx   # rcx = &B[i][j][0]

    # Precompute neighbor strides in bytes
    mov    %r14, %r9
    shl    $3, %r9          # r9 = n*8
    mov    %rbx, %r8
    shl    $3, %r8          # r8 = n2*8

    # Advance to k=1
    add    $8, %rdx
    add    $8, %rcx

    mov    %r14, %rsi
    sub    $2, %rsi         # rsi = n-2 iterations

.Lk1:
    movsd  (%rdx),   %xmm0  # center
    movsd  -8(%rdx), %xmm1  # k-1
    movsd  8(%rdx),  %xmm2  # k+1

    mov    %rdx, %rax
    sub    %r9, %rax
    movsd  (%rax), %xmm3    # j-1

    mov    %rdx, %rax
    add    %r9, %rax
    movsd  (%rax), %xmm4    # j+1

    mov    %rdx, %rax
    sub    %r8, %rax
    movsd  (%rax), %xmm5    # i-1

    mov    %rdx, %rax
    add    %r8, %rax
    movsd  (%rax), %xmm6    # i+1

    # result = 0.125 * (2*center + sum_of_6_neighbors)
    addsd  %xmm1, %xmm2
    addsd  %xmm3, %xmm4
    addsd  %xmm2, %xmm4
    addsd  %xmm5, %xmm6
    addsd  %xmm4, %xmm6
    addsd  %xmm0, %xmm0
    addsd  %xmm6, %xmm0
    mulsd  .Lc0125(%rip), %xmm0

    movsd  %xmm0, (%rcx)

    add    $8, %rdx
    add    $8, %rcx
    dec    %rsi
    jnz    .Lk1

    # j++
    add    $1, %r11
    lea    -1(%r14), %rax
    cmp    %r11, %rax
    jne    .Lj1

    # i++
    add    $1, %r10
    lea    -1(%r14), %rax
    cmp    %r10, %rax
    jne    .Li1

    # ===== Phase 2: B -> A (src=r12, dst=r13) =====
    mov    $1, %r10
.Li2:
    mov    $1, %r11
.Lj2:
    mov    %r10, %rax
    imul   %rbx, %rax
    mov    %r11, %rcx
    imul   %r14, %rcx
    add    %rcx, %rax
    shl    $3, %rax

    lea    (%r12, %rax, 1), %rdx   # rdx = &B[i][j][0]
    lea    (%r13, %rax, 1), %rcx   # rcx = &A[i][j][0]

    mov    %r14, %r9
    shl    $3, %r9
    mov    %rbx, %r8
    shl    $3, %r8

    add    $8, %rdx
    add    $8, %rcx

    mov    %r14, %rsi
    sub    $2, %rsi

.Lk2:
    movsd  (%rdx),   %xmm0
    movsd  -8(%rdx), %xmm1
    movsd  8(%rdx),  %xmm2

    mov    %rdx, %rax
    sub    %r9, %rax
    movsd  (%rax), %xmm3

    mov    %rdx, %rax
    add    %r9, %rax
    movsd  (%rax), %xmm4

    mov    %rdx, %rax
    sub    %r8, %rax
    movsd  (%rax), %xmm5

    mov    %rdx, %rax
    add    %r8, %rax
    movsd  (%rax), %xmm6

    addsd  %xmm1, %xmm2
    addsd  %xmm3, %xmm4
    addsd  %xmm2, %xmm4
    addsd  %xmm5, %xmm6
    addsd  %xmm4, %xmm6
    addsd  %xmm0, %xmm0
    addsd  %xmm6, %xmm0
    mulsd  .Lc0125(%rip), %xmm0

    movsd  %xmm0, (%rcx)

    add    $8, %rdx
    add    $8, %rcx
    dec    %rsi
    jnz    .Lk2

    add    $1, %r11
    lea    -1(%r14), %rax
    cmp    %r11, %rax
    jne    .Lj2

    add    $1, %r10
    lea    -1(%r14), %rax
    cmp    %r10, %rax
    jne    .Li2

    # Next timestep
    dec    %r15
    jnz    .Ltsteps

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size heat3d, .-heat3d
