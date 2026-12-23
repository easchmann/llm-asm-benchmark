.text
.globl mvt
mvt:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of rows/columns)
    # rsi = x1 (output, length n, to be accumulated)
    # rdx = x2 (output, length n, to be accumulated)
    # rcx = y_1 (input, length n)
    # r8 = y_2 (input, length n)
    # r9 = A (input matrix, n x n, row-major)
    
    # Part 1: x1[i] += A[i,:] * y_1
    xor %r10, %r10              # i = 0
    
.L_row_loop:
    cmp %rdi, %r10
    jge .L_row_done
    
    # Load x1[i]
    movsd (%rsi, %r10, 8), %xmm0
    xorpd %xmm1, %xmm1         # accumulator = 0.0
    
    xor %r11, %r11              # j = 0
    
.L_row_inner:
    cmp %rdi, %r11
    jge .L_row_inner_done
    
    # Calculate index: i*n + j
    mov %r10, %rax
    imul %rdi, %rax
    add %r11, %rax
    
    # Load A[i*n + j] and y_1[j]
    movsd (%r9, %rax, 8), %xmm2
    movsd (%rcx, %r11, 8), %xmm3
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r11
    jmp .L_row_inner
    
.L_row_inner_done:
    # x1[i] += accumulator
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi, %r10, 8)
    
    inc %r10
    jmp .L_row_loop
    
.L_row_done:
    # Part 2: x2[i] += A[:,i] * y_2
    xor %r10, %r10              # i = 0
    
.L_col_loop:
    cmp %rdi, %r10
    jge .L_done
    
    # Load x2[i]
    movsd (%rdx, %r10, 8), %xmm0
    xorpd %xmm1, %xmm1         # accumulator = 0.0
    
    xor %r11, %r11              # j = 0
    
.L_col_inner:
    cmp %rdi, %r11
    jge .L_col_inner_done
    
    # Calculate index: j*n + i
    mov %r11, %rax
    imul %rdi, %rax
    add %r10, %rax
    
    # Load A[j*n + i] and y_2[j]
    movsd (%r9, %rax, 8), %xmm2
    movsd (%r8, %r11, 8), %xmm3
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r11
    jmp .L_col_inner
    
.L_col_inner_done:
    # x2[i] += accumulator
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx, %r10, 8)
    
    inc %r10
    jmp .L_col_loop
    
.L_done:
    ret
