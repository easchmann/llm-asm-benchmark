.globl fft
fft:
    # rdi = n, rsi = tw, rdx = x, rcx = y
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Compute bits = log2(n)
    mov r8, 1
    xor r9, r9
    
    cmp rdi, 1
    jle .bits_done
    
.bits_loop:
    add r9, 1
    shl r8, 1
    cmp r8, rdi
    jl .bits_loop
    
.bits_done:
    # r9 = bits, rdi = n, rsi = tw, rdx = x, rcx = y
    
    # Bit-reverse copy
    xor r10, r10        # i = 0
    
.bit_rev_i_loop:
    cmp r10, rdi
    jge .bit_rev_done
    
    xor r11, r11        # r = 0
    xor r12, r12        # b = 0
    
.bit_rev_b_loop:
    cmp r12, r9
    jge .bit_rev_b_done
    
    # Extract bit b of i
    mov rax, r10
    mov cl, r12b
    shr rax, cl
    and rax, 1
    
    # Shift to position bits - 1 - b
    mov r13, r9
    sub r13, 1
    sub r13, r12
    mov cl, r13b
    shl rax, cl
    
    or r11, rax
    add r12, 1
    jmp .bit_rev_b_loop
    
.bit_rev_b_done:
    # Copy x[2*i] and x[2*i+1] to y[2*r]
    mov rax, r10
    shl rax, 4
    mov r12, r11
    shl r12, 4
    
    movsd xmm0, [rdx + rax]
    movsd xmm1, [rdx + rax + 8]
    movsd [rcx + r12], xmm0
    movsd [rcx + r12 + 8], xmm1
    
    add r10, 1
    jmp .bit_rev_i_loop
    
.bit_rev_done:
    # FFT stages
    mov r14, 2          # len = 2
    
.len_loop:
    cmp r14, rdi
    jg .len_loop_done
    
    # half = len / 2
    mov r15, r14
    shr r15, 1
    
    # step = n / len
    mov rax, rdi
    xor rdx, rdx
    mov r13, r14
    div r13
    mov r13, rax
    
    # s loop
    xor r10, r10        # s = 0
    
.s_loop:
    cmp r10, rdi
    jge .s_loop_done
    
    # j loop
    xor r11, r11        # j = 0
    
.j_loop:
    cmp r11, r15
    jge .j_loop_done
    
    # Get twiddle factor
    mov rax, r11
    imul rax, r13
    shl rax, 4
    
    movsd xmm0, [rsi + rax]
    movsd xmm1, [rsi + rax + 8]
    
    # Get indices
    mov rax, r10
    add rax, r11
    shl rax, 4
    mov r12, rax
    
    mov rax, r10
    add rax, r11
    add rax, r15
    shl rax, 4
    mov r8, rax
    
    # Load values
    movsd xmm2, [rcx + r12]
    movsd xmm3, [rcx + r12 + 8]
    movsd xmm4, [rcx + r8]
    movsd xmm5, [rcx + r8 + 8]
    
    # Compute tr = wr*b[0] - wi*b[1]
    movsd xmm6, xmm0
    mulsd xmm6, xmm4
    movsd xmm7, xmm1
    mulsd xmm7, xmm5
    subsd xmm6, xmm7
    
    # Compute ti = wr*b[1] + wi*b[0]
    movsd xmm7, xmm0
    mulsd xmm7, xmm5
    movsd xmm9, xmm1
    mulsd xmm9, xmm4
    addsd xmm7, xmm9
    
    # Update b[0] = a[0] - tr
    movsd xmm9, xmm2
    subsd xmm9, xmm6
    movsd [rcx + r8], xmm9
    
    # Update b[1] = a[1] - ti
    movsd xmm9, xmm3
    subsd xmm9, xmm7
    movsd [rcx + r8 + 8], xmm9
    
    # Update a[0] = a[0] + tr
    addsd xmm2, xmm6
    movsd [rcx + r12], xmm2
    
    # Update a[1] = a[1] + ti
    addsd xmm3, xmm7
    movsd [rcx + r12 + 8], xmm3
    
    add r11, 1
    jmp .j_loop
    
.j_loop_done:
    add r10, r14
    jmp .s_loop
    
.s_loop_done:
    shl r14, 1
    jmp .len_loop
    
.len_loop_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
