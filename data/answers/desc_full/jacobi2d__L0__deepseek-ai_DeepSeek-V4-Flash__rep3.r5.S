    .text
    .globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

jacobi2d:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %rbp

    mov    %rdi, %r14        # r14 = tsteps
    mov    %rsi, %r15        # r15 = n
    mov    %rdx, %r12        # r12 = A
    mov    %rcx, %r13        # r13 = B

    # n-1 for boundary checks
    mov    %r15, %rbp
    dec    %rbp              # rbp = n-1

    # 0.2 constant in xmm6
    movsd  .Lscale(%rip), %xmm6

.Ltloop:
    test   %r14, %r14
    jz     .Ldone
    dec    %r14              # tsteps--

    # ---- Phase 1: B from A ----
    # i runs 1..n-2
    mov    $1, %r10          # i = 1
.LrowB:
    cmp    %rbp, %r10
    jge    .LdoneB

    # row offset = i*n
    mov    %r10, %r11
    imul   %r15, %r11

    # A_cur = A + i*n
    lea    (%r12,%r11,8), %rdx
    # A_prev = A_cur - n*8
    mov    %r15, %rax
    shl    $3, %rax
    mov    %rdx, %rdi
    sub    %rax, %rdi
    # A_next = A_cur + n*8
    mov    %rdx, %r9
    add    %rax, %r9

    # B_cur = B + i*n
    lea    (%r13,%r11,8), %rcx

    # j loop 1..n-2
    mov    $1, %r8
.LcolB:
    cmp    %rbp, %r8
    jge    .LnextBrow

    movsd  (%rdx,%r8,8), %xmm0   # A[i][j]
    movsd  -8(%rdx,%r8,8), %xmm1 # A[i][j-1]
    movsd  8(%rdx,%r8,8), %xmm2  # A[i][j+1]
    movsd  (%r9,%r8,8), %xmm3    # A[i+1][j]
    movsd  (%rdi,%r8,8), %xmm4   # A[i-1][j]

    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm4, %xmm0
    mulsd  %xmm6, %xmm0
    movsd  %xmm0, (%rcx,%r8,8)

    inc    %r8
    jmp    .LcolB
.LnextBrow:
    inc    %r10
    jmp    .LrowB
.LdoneB:

    # ---- Phase 2: A from B ----
    mov    $1, %r10          # i = 1
.LrowA:
    cmp    %rbp, %r10
    jge    .LdoneA

    mov    %r10, %r11
    imul   %r15, %r11

    # B_cur = B + i*n
    lea    (%r13,%r11,8), %rdx
    mov    %r15, %rax
    shl    $3, %rax
    mov    %rdx, %rdi
    sub    %rax, %rdi
    mov    %rdx, %r9
    add    %rax, %r9

    # A_cur = A + i*n
    lea    (%r12,%r11,8), %rcx

    mov    $1, %r8
.LcolA:
    cmp    %rbp, %r8
    jge    .LnextArow

    movsd  (%rdx,%r8,8), %xmm0   # B[i][j]
    movsd  -8(%rdx,%r8,8), %xmm1 # B[i][j-1]
    movsd  8(%rdx,%r8,8), %xmm2  # B[i][j+1]
    movsd  (%r9,%r8,8), %xmm3    # B[i+1][j]
    movsd  (%rdi,%r8,8), %xmm4   # B[i-1][j]

    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm4, %xmm0
    mulsd  %xmm6, %xmm0
    movsd  %xmm0, (%rcx,%r8,8)

    inc    %r8
    jmp    .LcolA
.LnextArow:
    inc    %r10
    jmp    .LrowA
.LdoneA:

    jmp    .Ltloop

.Ldone:
    pop    %rbp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.section .rodata
.Lscale:
    .double 0.2
