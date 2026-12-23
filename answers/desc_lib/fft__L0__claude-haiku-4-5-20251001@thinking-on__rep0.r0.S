.section .text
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
    
    # Save n for later use
    mov r12, rdi
    
    # Calculate bits = log2(n)
    xor r8, r8          # r8 = bits = 0
    mov r9, 1           # r9 = 1 << bits
    
.Lcalc_bits:
    cmp r9, r12
    jge .Lcalc_bits_done
    inc r8
    shl r9, 1
    jmp .Lcalc_bits
    
.Lcalc_bits_done:
    # Bit reversal permutation
    xor r9, r9          # r9 = i
    
.Lbit_rev_outer:
    cmp r9, r12
    jge .Lbit_rev_outer_done
    
    # Calculate r = bit_reverse(i, bits)
    xor r10, r10        # r10 = r = 0
    xor r11, r11        # r11 = b = 0
    
.Lbit_rev_inner:
    cmp r11, r8
    jge .Lbit_rev_inner_done
    
    # r |= ((i >> b) & 1) << (bits - 1 - b)
    mov rax, r9
    mov rcx, r11
    shr rax, cl         # rax = i >> b
    and rax, 1
    
    mov rcx, r8
    dec rcx             # rcx = bits - 1
    sub rcx, r11        # rcx = bits - 1 - b
    shl rax, cl
    or r10, rax
    
    inc r11
    jmp .Lbit_rev_inner
    
.Lbit_rev_inner_done:
    # Copy x[2*i] and x[2*i+1] to y[2*r] and y[2*r+1]
    mov rax, r9
    shl rax, 4          # 16 bytes = 2 doubles
    movsd xmm0, [rdx + rax]
    movsd xmm1, [rdx + rax + 8]
    
    mov rax, r10
    shl rax, 4
    movsd [rcx + rax], xmm0
    movsd [rcx + rax + 8], xmm1
    
    inc r9
    jmp .Lbit_rev_outer
    
.Lbit_rev_outer_done:
    # FFT butterflies
    mov r13, 2          # r13 = len
    
.Llen_loop:
    cmp r13, r12
    jg .Llen_loop_done
    
    # half = len / 2
    mov r14, r13
    shr r14, 1
    
    # step = n / len
    mov rax, r12
    xor edx, edx
    mov rbx, r13
    div rbx
    mov r15, rax        # r15 = step
    
    # s loop
    xor r11, r11        # r11 = s
    
.Ls_loop:
    cmp r11, r12
    jge .Ls_loop_done
    
    # j loop
    xor r10, r10        # r10 = j
    
.Lj_loop:
    cmp r10, r14
    jge .Lj_loop_done
    
    # Load twiddle factors: wr = tw[2*j*step], wi = tw[2*j*step+1]
    mov rax, r10
    imul rax, r15       # rax = j * step
    shl rax, 4
    movsd xmm2, [rsi + rax]     # wr
    movsd xmm3, [rsi + rax + 8] # wi
    
    # Calculate pointers: a = y + 2*(s+j), b = y + 2*(s+j+half)
    mov rax, r11
    add rax, r10        # s + j
    shl rax, 4
    mov r9, rcx
    add r9, rax         # r9 = a
    
    mov rax, r11
    add rax, r10
    add rax, r14        # s + j + half
    shl rax, 4
    mov r8, rcx
    add r8, rax         # r8 = b
    
    # Load a[0], a[1], b[0], b[1]
    movsd xmm0, [r9]    # a[0]
    movsd xmm1, [r9 + 8]    # a[1]
    movsd xmm4, [r8]    # b[0]
    movsd xmm5, [r8 + 8]    # b[1]
    
    # tr = wr * b[0] - wi * b[1]
    movsd xmm6, xmm2
    mulsd xmm6, xmm4
    movsd xmm7, xmm3
    mulsd xmm7, xmm5
    subsd xmm6, xmm7
    
    # ti = wr * b[1] + wi * b[0]
    movsd xmm7, xmm2
    mulsd xmm7, xmm5
    movsd xmm10, xmm3
    mulsd xmm10, xmm4
    addsd xmm7, xmm10
    
    # b[0] = a[0] - tr
    movsd xmm10, xmm0
    subsd xmm10, xmm6
    movsd [r8], xmm10
    
    # b[1] = a[1] - ti
    movsd xmm10, xmm1
    subsd xmm10, xmm7
    movsd [r8 + 8], xmm10
    
    # a[0] = a[0] + tr
    addsd xmm0, xmm6
    movsd [r9], xmm0
    
    # a[1] = a[1] + ti
    addsd xmm1, xmm7
    movsd [r9 + 8], xmm1
    
    inc r10
    jmp .Lj_loop
    
.Lj_loop_done:
    add r11, r13        # s += len
    jmp .Ls_loop
    
.Ls_loop_done:
    shl r13, 1          # len *= 2
    jmp .Llen_loop
    
.Llen_loop_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
