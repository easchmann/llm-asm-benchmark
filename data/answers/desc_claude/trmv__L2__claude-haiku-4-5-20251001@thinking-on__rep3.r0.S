.globl trmv
.type trmv, @function
trmv:
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y
    
    test rdi, rdi
    jle .Lreturn
    
    xor r8, r8          # i = 0
    
.Lrow_loop:
    cmp r8, rdi
    jge .Lreturn
    
    xorpd xmm0, xmm0   # sum = 0.0
    
    # Compute row base offset i*n
    mov r10, r8
    imul r10, rdi       # r10 = i*n
    
    xor r9, r9          # j = 0
    
.Lcol_loop:
    cmp r9, r8
    jg .Lcol_done
    
    # Calculate offset: i*n + j
    lea rax, [r10 + r9]
    
    # Load L[i*n+j] and x[j], multiply and accumulate
    movsd xmm1, [rsi + rax*8]
    mulsd xmm1, [rdx + r9*8]
    addsd xmm0, xmm1
    
    inc r9
    jmp .Lcol_loop
    
.Lcol_done:
    movsd [rcx + r8*8], xmm0
    
    inc r8
    jmp .Lrow_loop
    
.Lreturn:
    ret
