.global atax
.text
atax:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8 = y
    # r9 = tmp
    
    # Initialize y to all zeros
    xor r10, r10            # index for y
    
.init_y_loop:
    cmp r10, rsi
    jge .init_y_done
    movsd xmm0, [rel .zero_val]
    movsd [r8 + r10*8], xmm0
    add r10, 1
    jmp .init_y_loop
    
.init_y_done:
    # Main loop: for each row i
    xor r10, r10            # i = 0
    
.row_loop:
    cmp r10, rdi
    jge .done
    
    # Compute tmp[i] = sum over j of A[i][j] * x[j]
    xorpd xmm0, xmm0       # accumulator for tmp[i]
    xor r11, r11            # j = 0
    
.tmp_loop:
    cmp r11, rsi
    jge .tmp_done
    
    # Load A[i*n + j] where offset is i*n*8 + j*8
    mov rax, r10
    imul rax, rsi
    add rax, r11
    movsd xmm1, [rdx + rax*8]
    
    # Load x[j]
    movsd xmm2, [rcx + r11*8]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    add r11, 1
    jmp .tmp_loop
    
.tmp_done:
    # Store tmp[i]
    movsd [r9 + r10*8], xmm0
    
    # Inner loop: for each column j, update y[j]
    xor r11, r11            # j = 0
    
.col_loop:
    cmp r11, rsi
    jge .col_loop_done
    
    # Load A[i*n + j]
    mov rax, r10
    imul rax, rsi
    add rax, r11
    movsd xmm1, [rdx + rax*8]
    
    # Load tmp[i]
    movsd xmm2, [r9 + r10*8]
    
    # Multiply
    mulsd xmm1, xmm2
    
    # Load y[j] and add
    movsd xmm3, [r8 + r11*8]
    addsd xmm3, xmm1
    
    # Store y[j]
    movsd [r8 + r11*8], xmm3
    
    add r11, 1
    jmp .col_loop
    
.col_loop_done:
    add r10, 1
    jmp .row_loop
    
.done:
    ret

.section .rodata
.zero_val:
    .double 0.0
