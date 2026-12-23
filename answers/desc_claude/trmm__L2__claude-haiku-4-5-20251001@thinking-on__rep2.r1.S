.globl trmm
trmm:
    xor %r8, %r8
.Louter:
    cmp %rdi, %r8
    jge .Lreturn
    
    xor %r9, %r9
.Lmiddle:
    cmp %rsi, %r9
    jge .Lnext_i
    
    # Load B[i,j] as the initial sum (contribution from diagonal A[i,i] = 1)
    mov %r8, %r11
    imul %rsi, %r11
    add %r9, %r11
    movsd (%rcx, %r11, 8), %xmm1
    
    # Start the inner loop from k = i+1
    mov %r8, %r10
    inc %r10
.Linner:
    cmp %rdi, %r10
    jge .Laccum_done
    
    # Load A[k,i]
    mov %r10, %r11
    imul %rdi, %r11
    add %r8, %r11
    movsd (%rdx, %r11, 8), %xmm2
    
    # Load B[k,j]
    mov %r10, %r11
    imul %rsi, %r11
    add %r9, %r11
    movsd (%rcx, %r11, 8), %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r10
    jmp .Linner
    
.Laccum_done:
    # Compute B[i,j] = alpha * sum
    mov %r8, %r11
    imul %rsi, %r11
    add %r9, %r11
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rcx, %r11, 8)
    
    inc %r9
    jmp .Lmiddle
    
.Lnext_i:
    inc %r8
    jmp .Louter
    
.Lreturn:
    ret
