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
    sub $8, %rsp

    # Use:
    #   r8  = n
    #   r9  = n-2 (interior count)
    #   r11 = row stride in bytes (n*8)

    mov %rsi, %r8
    lea -2(%rsi), %r9         # interior count
    imul $8, %r8, %r11        # row stride

    # Load 0.2 into ymm5 once
    vmovupd .Ltwo(%rip), %ymm5

outer_loop:
    test %rdi, %rdi
    jz done

    # Phase 1: B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
    mov $1, %r12              # i = 1
    mov %rdx, %r13            # ptrA = A + row stride (skip row 0)
    add %r11, %r13
    mov %rcx, %r14            # ptrB = B + row stride
    add %r11, %r14

row_loop1:
    cmp %r8, %r12
    jge phase2                # done first phase

    mov $1, %r15              # j = 1

col_loop1:
    cmp %r9, %r15
    jge next_row1

    # Compute base pointer for A[i][j-1]: (i-1)*stride + (j-1)*8 + A
    lea -8(%r13), %rax
    lea (%rax,%r15,8), %rax   # &A[i][j-1]

    # Load A[i][j-1..j+2], A[i][j..j+3], A[i][j+1..j+4]
    vmovupd (%rax), %ymm0
    vmovupd 8(%rax), %ymm1
    vmovupd 16(%rax), %ymm2

    # Load A[i-1][j] : address = A + (i-2)*stride + j*8
    lea -16(%r13), %rbx
    lea (%rbx,%r15,8), %rax
    vmovupd (%rax), %ymm3

    # Load A[i+1][j] : address = A + i*stride + j*8 (skip row i+1)
    lea 8(%r13), %rbx
    lea (%rbx,%r15,8), %rax
    vmovupd (%rax), %ymm4

    # Sum and scale
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0

    # Store to B[i][j..j+3]
    lea -8(%r14), %rax
    lea (%rax,%r15,8), %rax
    vmovupd %ymm0, (%rax)

    add $4, %r15
    jmp col_loop1

next_row1:
    add %r11, %r13
    add %r11, %r14
    inc %r12
    jmp row_loop1

phase2:
    # Phase 2: A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
    mov $1, %r12
    mov %rcx, %r13            # ptrB = B + row stride
    add %r11, %r13
    mov %rdx, %r14            # ptrA = A + row stride
    add %r11, %r14

row_loop2:
    cmp %r8, %r12
    jge done_inner

    mov $1, %r15

col_loop2:
    cmp %r9, %r15
    jge next_row2

    # Base for B[i][j-1]
    lea -8(%r13), %rax
    lea (%rax,%r15,8), %rax
    vmovupd (%rax), %ymm0
    vmovupd 8(%rax), %ymm1
    vmovupd 16(%rax), %ymm2

    # B[i-1][j]
    lea -16(%r13), %rbx
    lea (%rbx,%r15,8), %rax
    vmovupd (%rax), %ymm3

    # B[i+1][j]
    lea 8(%r13), %rbx
    lea (%rbx,%r15,8), %rax
    vmovupd (%rax), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0

    # Store to A[i][j..j+3]
    lea -8(%r14), %rax
    lea (%rax,%r15,8), %rax
    vmovupd %ymm0, (%rax)

    add $4, %r15
    jmp col_loop2

next_row2:
    add %r11, %r13
    add %r11, %r14
    inc %r12
    jmp row_loop2

done_inner:
    dec %rdi
    jmp outer_loop

done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .section .rodata
    .align 32
.Ltwo:
    .double 0.2, 0.2, 0.2, 0.2

    .text
    .size jacobi2d, .-jacobi2d
