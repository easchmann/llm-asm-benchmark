.globl spmv

spmv:
    # Arguments (System V x86-64 calling convention):
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # rsp+8 = y (stack argument)

    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = nrows
    # r13 = ncols
    # r14 = rowptr
    # r15 = col
    # rbx = val
    # r10 = x
    # rax will be used for y
    
    mov %rdi, %r12          # r12 = nrows
    mov %rsi, %r13          # r13 = ncols
    mov %rdx, %r14          # r14 = rowptr
    mov %rcx, %r15          # r15 = col
    mov %r8, %rbx           # rbx = val
    mov %r9, %r10           # r10 = x
    mov 16(%rbp), %rax      # rax = y (from stack)
    
    xor %r11, %r11          # r11 = row counter (0)
    
    # Main row loop
.L_row_loop:
    cmp %r11, %r12          # if row >= nrows
    jle .L_row_loop_end
    
    # Get row start and end indices from rowptr
    mov (%r14, %r11, 8), %rcx      # rcx = rowptr[row]
    mov 8(%r14, %r11, 8), %rdx     # rdx = rowptr[row+1]
    
    # Initialize accumulator for this row (as xmm0 = 0.0)
    xorpd %xmm0, %xmm0
    
    # Inner loop over nonzeros in this row
    cmp %rcx, %rdx          # if row_start >= row_end (empty row)
    jle .L_empty_row
    
    mov %rcx, %rsi          # rsi = nz counter
    
.L_nz_loop:
    cmp %rsi, %rdx          # if nz >= row_end
    jle .L_nz_loop_end
    
    # Get column index and value
    mov (%r15, %rsi, 8), %r9       # r9 = col[nz]
    movsd (%rbx, %rsi, 8), %xmm1   # xmm1 = val[nz]
    
    # Get x[col[nz]]
    movsd (%r10, %r9, 8), %xmm2    # xmm2 = x[col[nz]]
    
    # Multiply and add to accumulator
    mulsd %xmm2, %xmm1             # xmm1 = val[nz] * x[col[nz]]
    addsd %xmm1, %xmm0             # xmm0 += product
    
    inc %rsi
    jmp .L_nz_loop
    
.L_nz_loop_end:
.L_empty_row:
    # Store result y[row] = accumulator
    movsd %xmm0, (%rax, %r11, 8)
    
    inc %r11
    jmp .L_row_loop
    
.L_row_loop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
