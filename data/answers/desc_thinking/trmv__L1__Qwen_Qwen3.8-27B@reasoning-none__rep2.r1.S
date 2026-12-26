    .text
    .globl trmv
    .type trmv, @function
trmv:
    # System V AMD64 ABI:
    # rdi = n
    # rsi = L (base pointer)
    # rdx = x
    # rcx = y
    
    # Check if n <= 0
    test rdi, rdi
    jle .Lend
    
    mov r8, rsi      # r8 = L base
    mov r9, rdx      # r9 = x
    mov r10, rcx     # r10 = y
    
    mov r11, rax     # Save rax (not used yet, but keep it clean)
    xor eax, eax     # i = 0
    
.Louter:
    cmp rax, rdi
    jge .Lend
    
    # For row i, we compute y[i] = sum_{j=0}^{i} L[i][j] * x[j]
    # L[i][j] is at L + (i*n + j)*8
    # x[j] is at x + j*8
    
    # Compute the base of row i in L
    # L + i*n*8
    mov r12, rax
    imul r12, rdi    # r12 = i * n
    lea r13, [r8 + r12*8]   # r13 = &L[i][0]
    
    # Initialize accumulator to zero
    xorps xmm0, xmm0
    
    # j goes from 0 to i
    mov r14, rax     # r14 = i (last j index)
    xor r15, r15     # j = 0
    
.Linner:
    # L[i][j] is at r13 + j*8
    # x[j] is at r9 + j*8
    lea r16, [r13 + r15*8]
    movsd xmm1, [r16]
    lea r16, [r9 + r15*8]
    mulsd xmm1, [r16]
    addsd xmm0, xmm1
    
    inc r15
    cmp r15, r14
    jbe .Linner
    
    # Store result
    lea r16, [r10 + rax*8]
    movsd [r16], xmm0
    
    inc rax
    jmp .Louter
    
.Lend:
    vzeroupper
    ret
    
    .size trmv, .-trmv
