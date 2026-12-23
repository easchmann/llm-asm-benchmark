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

    # We'll use:
    #   r8  = n
    #   r9  = n-2 (interior size)
    #   r10 = 5*8 (stride for last row inner offset)
    #   r11 = jump to next row (n*8)

    mov %rsi, %r8
    lea -2(%rsi), %r9         # interior count
    imul $8, %r8, %r11        # row stride in bytes

    # Loop over tsteps
outer_loop:
    test %rdi, %rdi
    jz done

    # Phase 1: B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
    # Process interior rows i=1..n-2
    mov $1, %r12              # i = 1
    mov %rdx, %r13            # ptrA = A
    add %r11, %r13            # skip row 0
    mov %rcx, %r14            # ptrB = B
    add %r11, %r14

row_loop1:
    cmp %r8, %r12
    jge phase2                # after last interior row, go to phase2

    # for j=1..n-2
    # Use unrolled loop with AVX2 (4 doubles per iteration)
    mov $1, %r15              # j = 1
    # Align? We'll just use unaligned

col_loop1:
    cmp %r9, %r15
    jge next_row1

    # Load A[i][j-1], A[i][j], A[i][j+1]
    # Compute addresses:
    # base = r13 + (j-1)*8
    lea -8(%r13), %rax
    lea (%rax,%r15,8), %rax   # &A[i][j-1]

    vmovupd (%rax), %ymm0     # A[i][j-1..j+2] (4)
    vmovupd 8(%rax), %ymm1    # A[i][j..j+3]
    vmovupd 16(%rax), %ymm2   # A[i][j+1..j+4]

    # Load A[i-1][j], A[i+1][j]
    lea -8(%rdx), %rbx
    imul %r8, %r12, %rax      # row offset
    lea (%rbx,%rax,8), %rax   # &A[0][0] + row*i*8 ... but careful: we want row i-1
    # We'll do: + (i-1)*r11
    lea -8(%rdx), %rbx
    mov %r12, %r10
    dec %r10
    imul %r11, %r10
    lea (%rbx,%r10), %rax     # &A[i-1][0]
    lea (%rax,%r15,8), %rax   # &A[i-1][j]
    vmovupd (%rax), %ymm3     # A[i-1][j..j+3]

    lea 8(%rax), %rax         # &A[i+1][j]
    vmovupd (%rax), %ymm4     # A[i+1][j..j+3]

    # Sum: ymm0+ymm1+ymm2+ymm3+ymm4
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmovupd .Ltwo(%rip), %ymm5   # 0.2,0.2,0.2,0.2
    vmulpd %ymm5, %ymm0, %ymm0

    # Store to B[i][j..j+3]
    lea -8(%r14), %rax
    lea (%rax,%r15,8), %rax
    vmovupd %ymm0, (%rax)

    add $4, %r15
    jmp col_loop1

next_row1:
    # Move to next row for both A and B
    add %r11, %r13
    add %r11, %r14
    inc %r12
    jmp row_loop1

phase2:
    # Phase 2: A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
    mov $1, %r12
    mov %rcx, %r13            # ptrB
    add %r11, %r13            # skip row 0
    mov %rdx, %r14            # ptrA
    add %r11, %r14

row_loop2:
    cmp %r8, %r12
    jge done_inner

    mov $1, %r15

col_loop2:
    cmp %r9, %r15
    jge next_row2

    # Load B[i][j-1], B[i][j], B[i][j+1]
    lea -8(%r13), %rax
    lea (%rax,%r15,8), %rax
    vmovupd (%rax), %ymm0
    vmovupd 8(%rax), %ymm1
    vmovupd 16(%rax), %ymm2

    # Load B[i-1][j], B[i+1][j]
    lea -8(%rcx), %rbx
    mov %r12, %r10
    dec %r10
    imul %r11, %r10
    lea (%rbx,%r10), %rax
    lea (%rax,%r15,8), %rax
    vmovupd (%rax), %ymm3

    lea 8(%rax), %rax
    vmovupd (%rax), %ymm4

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd .Ltwo(%rip), %ymm5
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
    .size jacobi2d, .-jacobi2d
