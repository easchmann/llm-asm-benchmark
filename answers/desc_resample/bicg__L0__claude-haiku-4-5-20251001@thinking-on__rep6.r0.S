.globl bicg
bicg:
    push rbx
    mov rbx, [rsp + 16]      # Load r pointer from stack
    
    # Initialize s array to 0.0
    xor r10d, r10d           # i = 0
    xorpd xmm0, xmm0        # xmm0 = 0.0
    
.Linit_s:
    cmp r10, rdi
    jge .Linit_s_end
    movsd [rcx + r10*8], xmm0
    inc r10
    jmp .Linit_s
    
.Linit_s_end:
    
    # Main loop: for each row i
    xor r10d, r10d           # i = 0
    
.Louter:
    cmp r10, rsi
    jge .Ldone
    
    # Initialize q[i] = 0.0
    xorpd xmm0, xmm0
    movsd [r8 + r10*8], xmm0
    
    # Preload r[i] once per outer iteration
    movsd xmm2, [rbx + r10*8]
    
    # Inner loop: for each column j
    xor r11d, r11d           # j = 0
    
.Linner:
    cmp r11, rdi
    jge .Louter_next
    
    # Calculate index: i*m + j
    mov rax, r10
    imul rax, rdi
    add rax, r11
    
    # Load A[i*m + j] and p[j]
    movsd xmm1, [rdx + rax*8]
    movsd xmm3, [r9 + r11*8]
    
    # s[j] += r[i] * A[i*m + j]
    movsd xmm4, [rcx + r11*8]
    movsd xmm5, xmm1
    mulsd xmm5, xmm2         # r[i] * A[i*m + j]
    addsd xmm4, xmm5
    movsd [rcx + r11*8], xmm4
    
    # q[i] += A[i*m + j] * p[j]
    movsd xmm5, [r8 + r10*8]
    movsd xmm6, xmm1
    mulsd xmm6, xmm3         # A[i*m + j] * p[j]
    addsd xmm5, xmm6
    movsd [r8 + r10*8], xmm5
    
    inc r11
    jmp .Linner
    
.Louter_next:
    inc r10
    jmp .Louter
    
.Ldone:
    pop rbx
    ret
