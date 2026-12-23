.globl trmv
.align 16
trmv:
    # Compute y = L*x where L is a lower triangular n x n matrix
    # rdi = n (number of rows/columns)
    # rsi = L (pointer to matrix, row-major)
    # rdx = x (pointer to vector)
    # rcx = y (pointer to result vector)
    
    push rbx               # Save callee-saved register
    
    test rdi, rdi          # Check if n > 0
    jle .Ldone
    
    xor r8, r8             # i = 0 (row counter)
    mov rax, rsi           # rax points to L[i][0]
    
    mov r10, rdi
    shl r10, 3             # r10 = n * 8 (row stride in bytes)
    
.Louter_loop:
    cmp r8, rdi            # while i < n
    jge .Ldone
    
    # Initialize accumulator and column counter
    xorpd xmm0, xmm0      # sum = 0
    xor r9, r9             # j = 0 (column counter)
    mov r11, rdx           # r11 points to x[j]
    mov rbx, rax           # rbx points to L[i][j]
    
.Linner_loop:
    cmp r9, r8             # while j <= i
    jg .Lstore_result
    
    # Load L[i][j] and x[j]
    movsd xmm1, [rbx]      # xmm1 = L[i][j]
    movsd xmm2, [r11]      # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    # Advance pointers
    add rbx, 8             # Move to L[i][j+1]
    add r11, 8             # Move to x[j+1]
    inc r9                 # j++
    jmp .Linner_loop
    
.Lstore_result:
    # Store y[i]
    movsd [rcx + r8*8], xmm0
    
    # Move to next row
    add rax, r10           # rax points to L[i+1][0]
    inc r8                 # i++
    jmp .Louter_loop
    
.Ldone:
    pop rbx
    ret
