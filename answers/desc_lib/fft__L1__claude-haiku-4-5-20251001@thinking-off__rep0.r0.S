.globl fft

fft:
    # rdi = n
    # rsi = tw (twiddle factors)
    # rdx = x (input)
    # rcx = y (output)
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8          # align stack to 16 bytes
    
    # Handle n=1 case
    cmp rdi, 1
    jne .Ln_gt_1
    movsd xmm0, [rdx]   # load x[0].real
    movsd xmm1, [rdx+8]
    movsd [rcx], xmm0   # store y[0]
    movsd [rcx+8], xmm1
    jmp .Ldone
    
.Ln_gt_1:
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = tw
    mov r14, rdx        # r14 = x
    mov r15, rcx        # r15 = y
    
    # Outer loop: k from 0 to n-1
    xor rbx, rbx        # rbx = k
    
.Lk_loop:
    cmp rbx, r12
    jge .Ldone
    
    # Initialize accumulator for y[k]
    pxor xmm2, xmm2     # acc_real = 0
    pxor xmm3, xmm3     # acc_imag = 0
    
    # Inner loop: j from 0 to n-1
    xor r8, r8          # r8 = j
    
.Lj_loop:
    cmp r8, r12
    jge .Lj_loop_end
    
    # Load x[j] = x[2*j] + i*x[2*j+1]
    mov rax, r8
    sal rax, 1
    movsd xmm0, [r14 + rax*8]       # x[j].real
    movsd xmm1, [r14 + rax*8 + 8]   # x[j].imag
    
    # Calculate twiddle index: (j*k) mod n
    mov rax, r8
    imul rax, rbx       # rax = j*k
    xor rdx, rdx
    mov rcx, r12
    div rcx             # rdx = (j*k) mod n
    mov rax, rdx        # rax = twiddle_idx
    
    # Load twiddle factor w[(j*k) mod n]
    cmp rax, r12
    shr rcx, 1
    jge .Ltw_negative
    
    # twiddle_idx < n/2: use tw[twiddle_idx]
    mov r9, rax
    sal r9, 1
    movsd xmm4, [r13 + r9*8]        # tw[idx].real
    movsd xmm5, [r13 + r9*8 + 8]    # tw[idx].imag
    jmp .Ltw_loaded
    
.Ltw_negative:
    # twiddle_idx >= n/2: use -tw[twiddle_idx - n/2]
    mov r9, rax
    sub r9, rcx
    sal r9, 1
    movsd xmm4, [r13 + r9*8]        # tw[idx].real
    movsd xmm5, [r13 + r9*8 + 8]    # tw[idx].imag
    xorpd xmm4, [rel .Lsign_bit]    # negate real part
    xorpd xmm5, [rel .Lsign_bit]    # negate imag part
    
.Ltw_loaded:
    # Complex multiply: x[j] * w
    # (a + bi) * (c + di) = (ac - bd) + (ad + bc)i
    movsd xmm6, xmm0    # copy x.real
    movsd xmm7, xmm1    # copy x.imag
    
    mulsd xmm6, xmm4    # x.real * w.real
    mulsd xmm7, xmm5    # x.imag * w.imag
    subsd xmm6, xmm7    # real = x.real*w.real - x.imag*w.imag
    
    mulsd xmm0, xmm5    # x.real * w.imag
    mulsd xmm1, xmm4    # x.imag * w.real
    addsd xmm0, xmm1    # imag = x.real*w.imag + x.imag*w.real
    
    # Add to accumulator
    addsd xmm2, xmm6    # acc_real += product.real
    addsd xmm3, xmm0    # acc_imag += product.imag
    
    inc r8
    jmp .Lj_loop
    
.Lj_loop_end:
    # Store y[k] = acc_real + i*acc_imag
    mov rax, rbx
    sal rax, 1
    movsd [r15 + rax*8], xmm2       # y[k].real
    movsd [r15 + rax*8 + 8], xmm3   # y[k].imag
    
    inc rbx
    jmp .Lk_loop
    
.Ldone:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .data
.Lsign_bit: .quad 0x8000000000000000
