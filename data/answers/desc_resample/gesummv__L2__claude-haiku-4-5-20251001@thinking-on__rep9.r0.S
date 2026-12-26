.globl gesummv
gesummv:
    push rbp
    mov rbp, rsp
    
    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    xor r10, r10        # i = 0 (row counter)
    
.loop_rows:
    cmp r10, rdi        # if i >= n, done
    jge .done
    
    # Compute tmp[i] = A[i] . x
    xorpd xmm2, xmm2    # accumulator for dot product
    xor r11, r11        # j = 0 (column counter)
    
.loop_a:
    cmp r11, rdi        # if j >= n, go to next phase
    jge .a_done
    
    mov rax, r10        # rax = i
    imul rax, rdi       # rax = i * n
    add rax, r11        # rax = i * n + j
    
    movsd xmm3, [rsi + rax*8]   # xmm3 = A[i*n + j]
    movsd xmm4, [r8 + r11*8]    # xmm4 = x[j]
    mulsd xmm3, xmm4            # xmm3 *= xmm4
    addsd xmm2, xmm3            # accumulate
    
    inc r11
    jmp .loop_a
    
.a_done:
    # Store tmp[i]
    movsd [rcx + r10*8], xmm2
    
    # Compute y[i] = alpha * tmp[i] + beta * (B[i] . x)
    movsd xmm2, [rcx + r10*8]   # xmm2 = tmp[i]
    mulsd xmm2, xmm0            # xmm2 = alpha * tmp[i]
    
    # Compute B[i] . x
    xorpd xmm3, xmm3    # accumulator for dot product
    xor r11, r11        # j = 0
    
.loop_b:
    cmp r11, rdi        # if j >= n, done with dot product
    jge .b_done
    
    mov rax, r10        # rax = i
    imul rax, rdi       # rax = i * n
    add rax, r11        # rax = i * n + j
    
    movsd xmm4, [rdx + rax*8]   # xmm4 = B[i*n + j]
    movsd xmm5, [r8 + r11*8]    # xmm5 = x[j]
    mulsd xmm4, xmm5            # xmm4 *= xmm5
    addsd xmm3, xmm4            # accumulate
    
    inc r11
    jmp .loop_b
    
.b_done:
    # y[i] = alpha * tmp[i] + beta * (B[i] . x)
    mulsd xmm3, xmm1            # xmm3 = beta * (B[i] . x)
    addsd xmm2, xmm3            # xmm2 = alpha * tmp[i] + beta * (B[i] . x)
    movsd [r9 + r10*8], xmm2    # store y[i]
    
    inc r10
    jmp .loop_rows
    
.done:
    pop rbp
    ret
