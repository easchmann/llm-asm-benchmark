.globl spmv
spmv:
    push r12            # Preserve callee-saved r12
    
    mov r10, [rsp + 16] # r10 = y pointer (7th argument on stack)
    xor r11, r11        # r11 = i = 0 (outer loop counter)
    
.Louter:
    cmp r11, rdi        # if (i >= nrows)
    jge .Ldone          #   goto done
    
    mov rax, [rdx + r11*8]      # rax = rowptr[i]
    mov rsi, [rdx + r11*8 + 8]  # rsi = rowptr[i+1]
    
    xorpd xmm0, xmm0            # xmm0 = 0.0 (accumulator for sum)
    
    cmp rax, rsi                # if (rowptr[i] >= rowptr[i+1])
    jge .Lstore_result          #   skip inner loop (empty row)
    
.Linner:
    cmp rax, rsi                # if (k >= rowptr[i+1])
    jge .Lstore_result          #   exit inner loop
    
    movsd xmm1, [r8 + rax*8]    # xmm1 = val[k]
    mov r12, [rcx + rax*8]      # r12 = col[k]
    mulsd xmm1, [r9 + r12*8]    # xmm1 *= x[col[k]]
    addsd xmm0, xmm1            # xmm0 += xmm1
    
    inc rax                      # k++
    jmp .Linner
    
.Lstore_result:
    movsd [r10 + r11*8], xmm0   # y[i] = sum
    
    inc r11                      # i++
    jmp .Louter
    
.Ldone:
    pop r12             # Restore r12
    ret
