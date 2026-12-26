.text
.globl fft

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y

fft:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16
    
    # Save arguments
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = tw
    mov r14, rdx        # r14 = x
    mov r15, rcx        # r15 = y
    
    # Calculate bits = log2(n)
    mov rax, 1
    xor r8, r8          # r8 = bits
    
.bit_loop:
    cmp rax, r12
    jge .bit_loop_end
    inc r8
    shl rax, 1
    jmp .bit_loop
    
.bit_loop_end:
    # r8 now contains bits = log2(n)
    
    # First loop: bit-reversal permutation
    xor rbx, rbx        # rbx = i
    
.bit_rev_loop:
    cmp rbx, r12
    jge .bit_rev_end
    
    # Calculate bit-reversed index r
    mov rax, rbx        # rax = i
    xor r9, r9          # r9 = r (reversed)
    xor r10, r10        # r10 = b
    
.reverse_bits_loop:
    cmp r10, r8
    jge .reverse_bits_end
    
    # Get bit b of i
    mov r11, rax
    mov cl, r10b
    shr r11, cl
    and r11, 1
    
    # Get position bits - 1 - b
    mov rcx, r8
    sub rcx, 1
    sub rcx, r10
    
    # Shift and OR into r
    shl r11, cl
    or r9, r11
    
    inc r10
    jmp .reverse_bits_loop
    
.reverse_bits_end:
    # Copy x[2*i] and x[2*i+1] to y[2*r] and y[2*r+1]
    mov rax, rbx
    shl rax, 4          # rax = i * 16 (2 doubles = 16 bytes)
    mov rsi, r9
    shl rsi, 4          # rsi = r * 16
    
    movsd xmm0, [r14 + rax]
    movsd [r15 + rsi], xmm0
    movsd xmm0, [r14 + rax + 8]
    movsd [r15 + rsi + 8], xmm0
    
    inc rbx
    jmp .bit_rev_loop
    
.bit_rev_end:
    # Second loop: FFT iterations
    mov r8, 2           # r8 = len
    
.fft_len_loop:
    cmp r8, r12
    jg .fft_done
    
    # half = len / 2
    mov r9, r8
    shr r9, 1           # r9 = half
    
    # step = n / len
    mov rax, r12
    mov rcx, r8
    xor rdx, rdx
    div rcx
    mov r10, rax        # r10 = step
    
    # s loop
    xor r11, r11        # r11 = s
    
.fft_s_loop:
    cmp r11, r12
    jge .fft_s_loop_end
    
    # j loop
    xor rbx, rbx        # rbx = j
    
.fft_j_loop:
    cmp rbx, r9
    jge .fft_j_loop_end
    
    # wr = tw[2 * j * step]
    # wi = tw[2 * j * step + 1]
    mov rax, rbx
    imul rax, r10       # rax = j * step
    shl rax, 4          # rax *= 16 (2 doubles per complex)
    
    movsd xmm0, [r13 + rax]         # xmm0 = wr
    movsd xmm1, [r13 + rax + 8]     # xmm1 = wi
    
    # a = y + 2 * (s + j)
    # b = y + 2 * (s + j + half)
    mov rax, r11
    add rax, rbx        # rax = s + j
    mov rcx, rax
    add rcx, r9         # rcx = s + j + half
    
    shl rax, 4          # rax *= 16
    shl rcx, 4          # rcx *= 16
    
    # Load a and b values
    movsd xmm2, [r15 + rax]         # xmm2 = a[0]
    movsd xmm3, [r15 + rax + 8]     # xmm3 = a[1]
    movsd xmm4, [r15 + rcx]         # xmm4 = b[0]
    movsd xmm5, [r15 + rcx + 8]     # xmm5 = b[1]
    
    # Calculate tr = wr * b[0] - wi * b[1]
    movsd xmm6, xmm0
    mulsd xmm6, xmm4               # xmm6 = wr * b[0]
    movsd xmm7, xmm1
    mulsd xmm7, xmm5               # xmm7 = wi * b[1]
    subsd xmm6, xmm7               # xmm6 = tr
    
    # Calculate ti = wr * b[1] + wi * b[0]
    movsd xmm7, xmm0
    mulsd xmm7, xmm5               # xmm7 = wr * b[1]
    movsd xmm8, xmm1
    mulsd xmm8, xmm4               # xmm8 = wi * b[0]
    addsd xmm7, xmm8               # xmm7 = ti
    
    # b[0] = a[0] - tr
    movsd xmm8, xmm2
    subsd xmm8, xmm6
    movsd [r15 + rcx], xmm8
    
    # b[1] = a[1] - ti
    movsd xmm8, xmm3
    subsd xmm8, xmm7
    movsd [r15 + rcx + 8], xmm8
    
    # a[0] = a[0] + tr
    addsd xmm2, xmm6
    movsd [r15 + rax], xmm2
    
    # a[1] = a[1] + ti
    addsd xmm3, xmm7
    movsd [r15 + rax + 8], xmm3
    
    inc rbx
    jmp .fft_j_loop
    
.fft_j_loop_end:
    add r11, r8
    jmp .fft_s_loop
    
.fft_s_loop_end:
    shl r8, 1
    jmp .fft_len_loop
    
.fft_done:
    add rsp, 16
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
