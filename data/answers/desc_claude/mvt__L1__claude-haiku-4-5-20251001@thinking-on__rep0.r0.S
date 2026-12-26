.globl mvt
mvt:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A
    
    # First loop: x1[i] += sum_j(A[i*n + j] * y_1[j])
    xor %r10, %r10              # i = 0
    
.loop_rows:
    cmp %rdi, %r10              # if i >= n
    jge .rows_done
    
    movsd (%rsi, %r10, 8), %xmm0 # load x1[i]
    xor %r11, %r11              # j = 0
    
.loop_cols:
    cmp %rdi, %r11              # if j >= n
    jge .cols_done
    
    # Compute A[i*n + j]
    mov %r10, %rax              # rax = i
    imul %rdi, %rax             # rax = i*n
    add %r11, %rax              # rax = i*n + j
    movsd (%r9, %rax, 8), %xmm1 # xmm1 = A[i*n + j]
    
    movsd (%rcx, %r11, 8), %xmm2 # xmm2 = y_1[j]
    mulsd %xmm2, %xmm1          # xmm1 = A[i*n + j] * y_1[j]
    addsd %xmm1, %xmm0          # xmm0 += result
    
    inc %r11
    jmp .loop_cols
    
.cols_done:
    movsd %xmm0, (%rsi, %r10, 8) # store x1[i]
    inc %r10
    jmp .loop_rows
    
.rows_done:
    
    # Second loop: x2[i] += sum_j(A[j*n + i] * y_2[j])
    xor %r10, %r10              # i = 0
    
.loop_cols2:
    cmp %rdi, %r10              # if i >= n
    jge .cols2_done
    
    movsd (%rdx, %r10, 8), %xmm0 # load x2[i]
    xor %r11, %r11              # j = 0
    
.loop_rows2:
    cmp %rdi, %r11              # if j >= n
    jge .rows2_done
    
    # Compute A[j*n + i]
    mov %r11, %rax              # rax = j
    imul %rdi, %rax             # rax = j*n
    add %r10, %rax              # rax = j*n + i
    movsd (%r9, %rax, 8), %xmm1 # xmm1 = A[j*n + i]
    
    movsd (%r8, %r11, 8), %xmm2 # xmm2 = y_2[j]
    mulsd %xmm2, %xmm1          # xmm1 = A[j*n + i] * y_2[j]
    addsd %xmm1, %xmm0          # xmm0 += result
    
    inc %r11
    jmp .loop_rows2
    
.rows2_done:
    movsd %xmm0, (%rdx, %r10, 8) # store x2[i]
    inc %r10
    jmp .loop_cols2
    
.cols2_done:
    ret
