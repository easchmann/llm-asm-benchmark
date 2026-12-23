.globl fft
fft:
    # rdi = n
    # rsi = tw
    # rdx = x
    # rcx = y
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Calculate bits (log2(n))
    mov rax, 1
    xor r8, r8      # r8 = bits
    cmp rax, rdi
    jge .bits_done
.bits_loop:
    shl rax, 1
    inc r8
    cmp rax, rdi
    jl .bits_loop
.bits_done:
    # r8 = bits
    
    # Part 1: Bit Reversal
    xor r9, r9      # r9 = i
.br_loop:
    cmp r9, rdi
    jge .br_done
    
    # Calculate bit-reversed index
    xor r10, r10    # r10 = r (reversed index)
    xor r11, r11    # r11 = b
.br_bit_loop:
    cmp r11, r8
    jge .br_bit_done
    
    # Check if bit b of i is set
    bt r9, r11      # Test bit at position r11 in r9
    jnc .br_bit_skip
    
    # Bit is set, set it at position (bits - 1 - b)
    mov rax, r8
    sub rax, 1
    sub rax, r11
    bts r10, rax    # Set bit at position rax in r10
    
.br_bit_skip:
    inc r11
    jmp .br_bit_loop
    
.br_bit_done:
    # r10 = reversed index
    # Copy x[2*i] and x[2*i+1] to y[2*r10] and y[2*r10+1]
    mov rax, r9
    shl rax, 4      # rax = i * 16 (2 doubles per complex, 8 bytes each)
    mov r11, r10
    shl r11, 4      # r11 = r10 * 16
    
    # Load from x
    movsd xmm0, [rdx + rax]      # real part
    movsd xmm1, [rdx + rax + 8]  # imag part
    
    # Store to y
    movsd [rcx + r11], xmm0
    movsd [rcx + r11 + 8], xmm1
    
    inc r9
    jmp .br_loop
    
.br_done:
    # Part 2: FFT Butterflies
    mov r12, 2         # len = 2
.len_loop:
    cmp r12, rdi
    jg .len_done
    
    # half = len / 2
    mov r13, r12
    shr r13, 1          # r13 = half
    
    # step = n / len
    mov rax, rdi
    xor rdx, rdx        # Clear rdx for unsigned division
    div r12             # rax = quotient
    mov r14, rax        # r14 = step
    
    xor r15, r15        # s = 0
.s_loop:
    cmp r15, rdi
    jge .s_next_len
    
    xor r11, r11        # j = 0
.j_loop:
    cmp r11, r13
    jge .s_increment
    
    # wr = tw[2 * j * step]
    # wi = tw[2 * j * step + 1]
    mov rax, r11
    imul rax, r14       # j * step
    shl rax, 4          # * 16 (2 doubles)
    
    movsd xmm2, [rsi + rax]      # wr
    movsd xmm3, [rsi + rax + 8]  # wi
    
    # a = y + 2 * (s + j)
    mov rax, r15
    add rax, r11
    shl rax, 4          # * 16
    lea r9, [rcx + rax] # r9 = a
    
    # b = y + 2 * (s + j + half)
    mov rax, r15
    add rax, r11
    add rax, r13
    shl rax, 4          # * 16
    lea r10, [rcx + rax]# r10 = b
    
    # Load b[0] and b[1]
    movsd xmm4, [r10]       # b[0]
    movsd xmm5, [r10 + 8]   # b[1]
    
    # tr = wr * b[0] - wi * b[1]
    movsd xmm0, xmm2
    mulsd xmm0, xmm4        # wr * b[0]
    movsd xmm1, xmm3
    mulsd xmm1, xmm5        # wi * b[1]
    subsd xmm0, xmm1        # wr * b[0] - wi * b[1] = tr
    
    # ti = wr * b[1] + wi * b[0]
    movsd xmm1, xmm2
    mulsd xmm1, xmm5        # wr * b[1]
    movsd xmm6, xmm3
    mulsd xmm6, xmm4        # wi * b[0]
    addsd xmm1, xmm6        # wr * b[1] + wi * b[0] = ti
    
    # Load a[0] and a[1]
    movsd xmm6, [r9]        # a[0]
    movsd xmm7, [r9 + 8]    # a[1]
    
    # b[0] = a[0] - tr
    movsd xmm8, xmm6
    subsd xmm8, xmm0
    movsd [r10], xmm8
    
    # b[1] = a[1] - ti
    movsd xmm8, xmm7
    subsd xmm8, xmm1
    movsd [r10 + 8], xmm8
    
    # a[0] = a[0] + tr
    addsd xmm6, xmm0
    movsd [r9], xmm6
    
    # a[1] = a[1] + ti
    addsd xmm7, xmm1
    movsd [r9 + 8], xmm7
    
    inc r11
    jmp .j_loop
    
.s_increment:
    add r15, r12            # s += len
    jmp .s_loop
    
.s_next_len:
    shl r12, 1              # len *= 2
    jmp .len_loop
    
.len_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
