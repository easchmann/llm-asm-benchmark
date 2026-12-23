    .globl jacobi2d
    .type jacobi2d, @function
    .section .rodata
.Lc02:
    .double 0.2
    .previous

jacobi2d:
    push %r12
    push %r13
    push %r14
    push %r15
    push %r10
    push %r11
    push %r8
    push %r9

    mov %rdi, %r14        # tsteps
    mov %rsi, %r15        # n
    mov %rdx, %r12        # A
    mov %rcx, %r13        # B

    test %r14, %r14
    jle .Ldone

    # stride = n * 8
    mov %r15, %r11
    shl $3, %r11

    # Load 0.2
    movsd .Lc02(%rip), %xmm0

.Ltstep:
    # ===== Pass 1: compute B interior from A =====
    mov $1, %r8           # i = 1
.Lp1i:
    # loop while i+1 < n, i.e., i < n-1
    mov %r8, %rax
    inc %rax
    cmp %r15, %rax
    jge .Lstart_p2

    # &A[i][0]
    mov %r8, %rax
    imul %r11, %rax
    lea (%r12, %rax), %r9

    # &A[i-1][0]
    mov %r9, %rax
    sub %r11, %rax
    mov %rax, %r10

    # &A[i+1][0]
    lea (%r9, %r11), %rax
    mov %rax, %rcx

    # &B[i][0]
    mov %r8, %rax
    imul %r11, %rax
    lea (%r13, %rax), %rax
    mov %rax, %rdi

    # j loop
    mov $1, %rsi
.Lp1j:
    mov %rsi, %rax
    inc %rax
    cmp %r15, %rax
    jge .Lnpi1

    # offset = j * 8
    mov %rsi, %rax
    shl $3, %rax

    # Gather 5 neighbors from A
    movsd  (%r9,  %rax), %xmm1   # A[i][j]
    movsd -8(%r9,  %rax), %xmm2  # A[i][j-1]
    movsd  8(%r9,  %rax), %xmm3  # A[i][j+1]
    movsd  (%r10, %rax), %xmm4   # A[i-1][j]
    movsd  (%rcx, %rax), %xmm5   # A[i+1][j]

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    mulsd %xmm0, %xmm1

    movsd %xmm1, (%rdi, %rax)

    inc %rsi
    jmp .Lp1j

.Lnpi1:
    inc %r8
    jmp .Lp1i

.Lstart_p2:
    # ===== Pass 2: compute A interior from B =====
    mov $1, %r8           # i = 1
.Lp2i:
    mov %r8, %rax
    inc %rax
    cmp %r15, %rax
    jge .Ldone_tstep

    # &B[i][0]
    mov %r8, %rax
    imul %r11, %rax
    lea (%r13, %rax), %r9

    # &B[i-1][0]
    mov %r9, %rax
    sub %r11, %rax
    mov %rax, %r10

    # &B[i+1][0]
    lea (%r9, %r11), %rax
    mov %rax, %rcx

    # &A[i][0]
    mov %r8, %rax
    imul %r11, %rax
    lea (%r12, %rax), %rax
    mov %rax, %rdi

    # j loop
    mov $1, %rsi
.Lp2j:
    mov %rsi, %rax
    inc %rax
    cmp %r15, %rax
    jge .Lnpi2

    mov %rsi, %rax
    shl $3, %rax

    movsd  (%r9,  %rax), %xmm1   # B[i][j]
    movsd -8(%r9,  %rax), %xmm2  # B[i][j-1]
    movsd  8(%r9,  %rax), %xmm3  # B[i][j+1]
    movsd  (%r10, %rax), %xmm4   # B[i-1][j]
    movsd  (%rcx, %rax), %xmm5   # B[i+1][j]

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    mulsd %xmm0, %xmm1

    movsd %xmm1, (%rdi, %rax)

    inc %rsi
    jmp .Lp2j

.Lnpi2:
    inc %r8
    jmp .Lp2i

.Ldone_tstep:
    dec %r14
    jne .Ltstep

.Ldone:
    pop %r9
    pop %r8
    pop %r11
    pop %r10
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
    .size jacobi2d, .-jacobi2d
