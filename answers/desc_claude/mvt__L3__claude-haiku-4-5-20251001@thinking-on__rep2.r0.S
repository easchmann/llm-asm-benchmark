.text
.globl mvt

mvt:
    # Arguments (System V x86-64 calling convention):
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8 = y_2
    # r9 = A
    
    # Early exit if n < 1 (though spec says n >= 1)
    cmp $1, %rdi
    jl .mvt_end
    
    # ===== Part 1: x1 += A * y_1 =====
    # For each row i: x1[i] += sum(A[i*n + j] * y_1[j] for j in 0..n-1)
    
    xor %rax, %rax          # rax = row counter i
    
.loop_x1_rows:
    cmp %rax, %rdi          # compare i with n
    jle .done_x1            # jump if i >= n
    
    # Load x1[i] into xmm0
    movsd (%rsi, %rax, 8), %xmm0
    # Initialize accumulator to 0
    xorpd %xmm1, %xmm1
    
    xor %r10, %r10          # r10 = column counter j
    
.loop_x1_cols:
    cmp %r10, %rdi          # compare j with n
    jle .done_x1_row        # jump if j >= n
    
    # Calculate linear index: i*n + j
    mov %rax, %r11
    imul %rdi, %r11         # r11 = i * n
    add %r10, %r11          # r11 = i*n + j
    
    # Load A[i*n + j] and y_1[j]
    movsd (%r9, %r11, 8), %xmm2
    movsd (%rcx, %r10, 8), %xmm3
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r10
    jmp .loop_x1_cols
    
.done_x1_row:
    # Store x1[i] += accumulated sum
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi, %rax, 8)
    
    inc %rax
    jmp .loop_x1_rows
    
.done_x1:
    # ===== Part 2: x2 += A^T * y_2 =====
    # For each column j: x2[j] += sum(A[i*n + j] * y_2[i] for i in 0..n-1)
    
    xor %r10, %r10          # r10 = column counter j
    
.loop_x2_cols:
    cmp %r10, %rdi          # compare j with n
    jle .done_x2            # jump if j >= n
    
    # Load x2[j] into xmm0
    movsd (%rdx, %r10, 8), %xmm0
    # Initialize accumulator to 0
    xorpd %xmm1, %xmm1
    
    xor %rax, %rax          # rax = row counter i
    
.loop_x2_rows:
    cmp %rax, %rdi          # compare i with n
    jle .done_x2_col        # jump if i >= n
    
    # Calculate linear index: i*n + j
    mov %rax, %r11
    imul %rdi, %r11         # r11 = i * n
    add %r10, %r11          # r11 = i*n + j
    
    # Load A[i*n + j] and y_2[i]
    movsd (%r9, %r11, 8), %xmm2
    movsd (%r8, %rax, 8), %xmm3
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rax
    jmp .loop_x2_rows
    
.done_x2_col:
    # Store x2[j] += accumulated sum
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdx, %r10, 8)
    
    inc %r10
    jmp .loop_x2_cols
    
.done_x2:
.mvt_end:
    ret
