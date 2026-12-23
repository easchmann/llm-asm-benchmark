    .globl heat3d
    .text

heat3d:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r9
    push   %r10
    push   %r11
    push   %r8

    mov    %rdi, %r14
    mov    %rsi, %r12
    mov    %rdx, %r13
    mov    %rcx, %rbx

    # r14 = tsteps, r12 = n, r13 = A, rbx = B

    # n2 = n * n
    mov    %r12, %rax
    mul    %r12
    mov    %rax, %r15          # r15 = n^2

    # i_step = n^2 * 8 bytes
    mov    %r15, %rax
    shl    $3, %rax
    mov    %rax, %r11          # r11 = i step in bytes

    # j_step = n * 8 bytes
    mov    %r12, %rax
    shl    $3, %rax
    mov    %rax, %r10          # r10 = j step in bytes

    # n-2 for loop bound
    lea    -2(%r12), %r12

    test   %r14, %r14
    jle    .finish

.time_loop:
    # Pass 1: B from A
    mov    $1, %r8
.i1:
    cmp    %r12, %r8
    jg     .i1d
    mov    $1, %r9
.j1:
    cmp    %r12, %r9
    jg     .j1d
    # base offset for (i, j, 0) in bytes
    mov    %r8, %rax
    imul   %r11, %rax          # i * i_step
    mov    %r9, %rcx
    imul   %r10, %rcx          # j * j_step
    add    %rcx, %rax          # rax = (i*n^2 + j*n) * 8 = base byte offset for k=0
    mov    $1, %rcx            # k = 1
.k1:
    cmp    %r12, %rcx
    jg     .k1d
    # byte offset for (i,j,k) = rax + k*8
    mov    %rax, %rsi
    mov    %rcx, %rdx
    shl    $3, %rdx
    add    %rdx, %rsi          # rsi = byte offset for (i,j,k) in A
    movsd  (%r13,%rsi), %xmm0  # A[i][j][k]
    mov    %rsi, %rdx
    add    %r11, %rdx
    movsd  (%r13,%rdx), %xmm1  # A[i+1][j][k]
    mov    %rsi, %rdx
    sub    %r11, %rdx
    movsd  (%r13,%rdx), %xmm2  # A[i-1][j][k]
    mov    %rsi, %rdx
    add    %r10, %rdx
    movsd  (%r13,%rdx), %xmm3  # A[i][j+1][k]
    mov    %rsi, %rdx
    sub    %r10, %rdx
    movsd  (%r13,%rdx), %xmm4  # A[i][j-1][k]
    mov    %rsi, %rdx
    add    $8, %rdx
    movsd  (%r13,%rdx), %xmm5  # A[i][j][k+1]
    mov    %rsi, %rdx
    sub    $8, %rdx
    movsd  (%r13,%rdx), %xmm6  # A[i][j][k-1]
    # sum = A[i+1][j][k] + A[i-1][j][k] + A[i][j+1][k] + A[i][j-1][k] + A[i][j][k+1] + A[i][j][k-1]
    addsd  %xmm2, %xmm1
    addsd  %xmm3, %xmm1
    addsd  %xmm4, %xmm1
    addsd  %xmm5, %xmm1
    addsd  %xmm6, %xmm1
    # result = A[i][j][k]*0.25 + sum*0.125
    # Use bit tricks: 0.25 = 2^-2, 0.125 = 2^-3
    # Multiply by 0.125: shift exponent by -3
    # Multiply by 0.25: shift exponent by -2
    # For double, exponent is bits 52-62. Shifting exponent by -3 means subtracting 3 from exponent.
    # We can do: load constant and multiply, or use bit manipulation.
    # Let's just use constants.
    movsd  .Lc_125(%rip), %xmm7
    mulsd  %xmm7, %xmm1
    movsd  .Lc_25(%rip), %xmm7
    mulsd  %xmm7, %xmm0
    addsd  %xmm0, %xmm1
    # Store to B[i][j][k]
    movsd  %xmm1, (%rbx,%rsi)
    inc    %rcx
    jmp    .k1
.k1d:
    inc    %r9
    jmp    .j1
.j1d:
    inc    %r8
    jmp    .i1
.i1d:
    # Pass 2: A from B
    mov    $1, %r8
.i2:
    cmp    %r12, %r8
    jg     .i2d
    mov    $1, %r9
.j2:
    cmp    %r12, %r9
    jg     .j2d
    mov    %r8, %rax
    imul   %r11, %rax
    mov    %r9, %rcx
    imul   %r10, %rcx
    add    %rcx, %rax
    mov    $1, %rcx
.k2:
    cmp    %r12, %rcx
    jg     .k2d
    mov    %rax, %rsi
    mov    %rcx, %rdx
    shl    $3, %rdx
    add    %rdx, %rsi
    movsd  (%rbx,%rsi), %xmm0  # B[i][j][k]
    mov    %rsi, %rdx
    add    %r11, %rdx
    movsd  (%rbx,%rdx), %xmm1  # B[i+1][j][k]
    mov    %rsi, %rdx
    sub    %r11, %rdx
    movsd  (%rbx,%rdx), %xmm2  # B[i-1][j][k]
    mov    %rsi, %rdx
    add    %r10, %rdx
    movsd  (%rbx,%rdx), %xmm3  # B[i][j+1][k]
    mov    %rsi, %rdx
    sub    %r10, %rdx
    movsd  (%rbx,%rdx), %xmm4  # B[i][j-1][k]
    mov    %rsi, %rdx
    add    $8, %rdx
    movsd  (%rbx,%rdx), %xmm5  # B[i][j][k+1]
    mov    %rsi, %rdx
    sub    $8, %rdx
    movsd  (%rbx,%rdx), %xmm6  # B[i][j][k-1]
    addsd  %xmm2, %xmm1
    addsd  %xmm3, %xmm1
    addsd  %xmm4, %xmm1
    addsd  %xmm5, %xmm1
    addsd  %xmm6, %xmm1
    movsd  .Lc_125(%rip), %xmm7
    mulsd  %xmm7, %xmm1
    movsd  .Lc_25(%rip), %xmm7
    mulsd  %xmm7, %xmm0
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%r13,%rsi)
    inc    %rcx
    jmp    .k2
.k2d:
    inc    %r9
    jmp    .j2
.j2d:
    inc    %r8
    jmp    .i2
.i2d:
    dec    %r14
    jg     .time_loop

.finish:
    pop    %r8
    pop    %r11
    pop    %r10
    pop    %r9
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .data
.Lc_125: .double 0.125
.Lc_25:  .double 0.25
