.text
.globl jacobi2d
.type jacobi2d, @function

# Constant 0.2 as a 64-bit double
.section .rodata
.align 8
.Ld_0_2:
    .double 0.2

.text
jacobi2d:
    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Set up register allocations
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    mov %rsi, %r12          # r12 = n
    lea -1(%rsi), %r13      # r13 = n - 1 (loop bound for i)
    mov %rdx, %rbx          # rbx = A base
    mov %rcx, %rbp          # rbp = B base
    mov %rdi, %r14          # r14 = tsteps (outer loop counter)
    mov %r12, %r15          # r15 = n*8 (byte stride per row)
    shl $3, %r15            # r15 = n * 8

    # Load 0.2 scalar constant into xmm5 (we'll keep it loaded)
    vmovsd .Ld_0_2(%rip), %xmm5

    # Outer time loop
    test %r14, %r14
    jle .Ldone

.Ltime_loop:
    # Pass 1: Compute B interior from A
    mov $1, %rsi            # i = 1

.Lpass1_row:
    cmp %r13, %rsi
    jge .Lpass1_done

    # Row pointers for A (source) and B (dest)
    mov %rsi, %rax
    imul %r12, %rax         # rax = i * n (element offset)
    shl $3, %rax            # rax = i * n * 8 (byte offset)
    lea (%rbx, %rax), %r8   # r8 = A + i*n*8 (current row of A)
    lea (%rbp, %rax), %r9   # r9 = B + i*n*8 (current row of B)
    sub %r15, %r10          # r10 = r8 - n*8 = A + (i-1)*n*8 (prev row of A)
    add %r15, %r11          # r11 = r8 + n*8 = A + (i+1)*n*8 (next row of A)
    mov %r8, %r10
    sub %r15, %r10          # r10 = A + (i-1)*n*8
    mov %r8, %r11
    add %r15, %r11          # r11 = A + (i+1)*n*8

    # Column loop for interior j = 1 to n-2
    mov $1, %rdx            # j = 1
    mov %r13, %rcx
    dec %rcx                # rcx = n - 2 (last interior column index)

.Lpass1_col:
    cmp %rcx, %rdx
    jg .Lpass1_row_next

    # Scalar: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
    mov %rdx, %rax
    shl $3, %rax            # rax = j * 8

    vmovsd (%r8, %rax), %xmm0          # A[i][j]
    vmovsd -8(%r8, %rax), %xmm1         # A[i][j-1]
    vmovsd 8(%r8, %rax), %xmm2          # A[i][j+1]
    vmovsd (%r10, %rax), %xmm3          # A[i-1][j]
    vmovsd (%r11, %rax), %xmm4          # A[i+1][j]

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm5, %xmm0, %xmm0

    vmovsd %xmm0, (%r9, %rax)

    inc %rdx
    jmp .Lpass1_col

.Lpass1_row_next:
    inc %rsi
    jmp .Lpass1_row

.Lpass1_done:
    # Pass 2: Compute A interior from B
    mov $1, %rsi            # i = 1

.Lpass2_row:
    cmp %r13, %rsi
    jge .Lpass2_done

    # Row pointers for B (source) and A (dest)
    mov %rsi, %rax
    imul %r12, %rax
    shl $3, %rax
    lea (%rbp, %rax), %r8   # r8 = B + i*n*8 (current row of B, source)
    lea (%rbx, %rax), %r9   # r9 = A + i*n*8 (current row of A, dest)
    mov %r8, %r10
    sub %r15, %r10          # r10 = B + (i-1)*n*8
    mov %r8, %r11
    add %r15, %r11          # r11 = B + (i+1)*n*8

    mov $1, %rdx
    mov %r13, %rcx
    dec %rcx                # rcx = n - 2

.Lpass2_col:
    cmp %rcx, %rdx
    jg .Lpass2_row_next

    # Scalar: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])
    mov %rdx, %rax
    shl $3, %rax

    vmovsd (%r8, %rax), %xmm0          # B[i][j]
    vmovsd -8(%r8, %rax), %xmm1         # B[i][j-1]
    vmovsd 8(%r8, %rax), %xmm2          # B[i][j+1]
    vmovsd (%r10, %rax), %xmm3          # B[i-1][j]
    vmovsd (%r11, %rax), %xmm4          # B[i+1][j]

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vaddsd %xmm4, %xmm0, %xmm0
    vmulsd %xmm5, %xmm0, %xmm0

    vmovsd %xmm0, (%r9, %rax)

    inc %rdx
    jmp .Lpass2_col

.Lpass2_row_next:
    inc %rsi
    jmp .Lpass2_row

.Lpass2_done:
    dec %r14
    jne .Ltime_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size jacobi2d, .-jacobi2d
