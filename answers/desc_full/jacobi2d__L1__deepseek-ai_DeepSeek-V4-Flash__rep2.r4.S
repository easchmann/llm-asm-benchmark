    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # Arguments:
    #   rdi = tsteps
    #   rsi = n
    #   rdx = A
    #   rcx = B

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    sub $8, %rsp

    # Keep n in r8, stride (n*8) in r9
    mov %rsi, %r8
    imul $8, %r8, %r9

    # Load 0.2 constant into xmm5
    movsd .Ltwo(%rip), %xmm5

outer_loop:
    test %rdi, %rdi
    jz done

    # Phase 1: B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
    # For each interior row i (1..n-2), for each interior col j (1..n-2)
    mov $1, %r12              # i = 1
    mov %rdx, %r13            # ptrA = A + i * stride
    add %r9, %r13
    mov %rcx, %r14            # ptrB = B + i * stride
    add %r9, %r14

row_loop1:
    cmp %r8, %r12
    jge phase2                # done first phase when i >= n

    # For row i, iterate columns j from 1 to n-2
    mov $1, %r15              # j = 1
    lea -2(%r8), %rbx         # rbx = n-2, max interior col

col_loop1:
    cmp %rbx, %r15
    jg next_row1              # if j > n-2, done row

    # Compute addresses:
    # A[i][j] at (r13 + (j-1)*8) since r13 = &A[i][0]
    # A[i][j-1] at (r13 + (j-2)*8)
    # A[i][j+1] at (r13 + j*8)
    # A[i-1][j] at (r13 - r9 + (j-1)*8)
    # A[i+1][j] at (r13 + r9 + (j-1)*8)

    # Load A[i][j]
    mov (%r13,%r15,8), %rax
    # Convert to double and scale
    # We'll use xmm0 for A[i][j], xmm1 for A[i][j-1], etc.
    # Actually we do double arithmetic, so load doubles directly.

    # Load A[i][j-1]
    lea -8(%r13), %rax
    movsd (%rax,%r15,8), %xmm0

    # Load A[i][j]
    movsd (%r13,%r15,8), %xmm1

    # Load A[i][j+1]
    lea 8(%r13), %rax
    movsd (%rax,%r15,8), %xmm2

    # Load A[i-1][j] - pointer to row i-1
    mov %r13, %rax
    sub %r9, %rax
    movsd (%rax,%r15,8), %xmm3

    # Load A[i+1][j] - pointer to row i+1
    mov %r13, %rax
    add %r9, %rax
    movsd (%rax,%r15,8), %xmm4

    # Sum: xmm0 = A[i][j-1] + A[i][j] + A[i][j+1] + A[i-1][j] + A[i+1][j]
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0

    # Multiply by 0.2
    mulsd %xmm5, %xmm0

    # Store to B[i][j]
    movsd %xmm0, (%r14,%r15,8)

    inc %r15
    jmp col_loop1

next_row1:
    add %r9, %r13
    add %r9, %r14
    inc %r12
    jmp row_loop1

phase2:
    # Phase 2: A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
    mov $1, %r12
    mov %rcx, %r13            # ptrB = B + i * stride
    add %r9, %r13
    mov %rdx, %r14            # ptrA = A + i * stride
    add %r9, %r14

row_loop2:
    cmp %r8, %r12
    jge done_inner

    mov $1, %r15
    lea -2(%r8), %rbx

col_loop2:
    cmp %rbx, %r15
    jg next_row2

    # Similar to phase1 but swapping B for A in source and destination
    # B[i][j-1]
    lea -8(%r13), %rax
    movsd (%rax,%r15,8), %xmm0

    # B[i][j]
    movsd (%r13,%r15,8), %xmm1

    # B[i][j+1]
    lea 8(%r13), %rax
    movsd (%rax,%r15,8), %xmm2

    # B[i-1][j]
    mov %r13, %rax
    sub %r9, %rax
    movsd (%rax,%r15,8), %xmm3

    # B[i+1][j]
    mov %r13, %rax
    add %r9, %rax
    movsd (%rax,%r15,8), %xmm4

    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0

    # Store to A[i][j]
    movsd %xmm0, (%r14,%r15,8)

    inc %r15
    jmp col_loop2

next_row2:
    add %r9, %r13
    add %r9, %r14
    inc %r12
    jmp row_loop2

done_inner:
    dec %rdi
    jmp outer_loop

done:
    add $8, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .section .rodata
    .align 8
.Ltwo:
    .double 0.2

    .text
    .size jacobi2d, .-jacobi2d
