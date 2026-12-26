.globl trmm
trmm:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A (base address)
    # rcx = B (base address)
    
    movsd %xmm0, %xmm1      # xmm1 = alpha
    
    xor %r8, %r8            # j = 0
loop_j:
    cmp %r8, %rsi
    jge done
    
    mov %rdi, %r9
    sub $1, %r9             # i = m-1
    
loop_i:
    cmp $-1, %r9
    je next_j
    
    # Load B[i,j]
    mov %r9, %r11
    imul %rsi, %r11
    add %r8, %r11
    movsd (%rcx, %r11, 8), %xmm2
    
    # Multiply by alpha
    mulsd %xmm1, %xmm2
    
    # Accumulate sum of A[i,k] * B[k,j] for k < i
    xorpd %xmm3, %xmm3
    
    xor %r10, %r10          # k = 0
loop_k:
    cmp %r10, %r9
    jge sum_done
    
    # Load A[i,k]
    mov %r9, %r11
    imul %rdi, %r11
    add %r10, %r11
    movsd (%rdx, %r11, 8), %xmm4
    
    # Load B[k,j]
    mov %r10, %r11
    imul %rsi, %r11
    add %r8, %r11
    movsd (%rcx, %r11, 8), %xmm5
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    add $1, %r10
    jmp loop_k
    
sum_done:
    # Multiply sum by alpha and add
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    
    # Store result in B[i,j]
    mov %r9, %r11
    imul %rsi, %r11
    add %r8, %r11
    movsd %xmm2, (%rcx, %r11, 8)
    
    sub $1, %r9
    jmp loop_i
    
next_j:
    add $1, %r8
    jmp loop_j
    
done:
    ret
