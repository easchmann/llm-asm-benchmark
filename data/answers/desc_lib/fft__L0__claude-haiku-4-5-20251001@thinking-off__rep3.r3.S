.globl fft

.text
fft:
    # rdi = n
    # rsi = tw
    # rdx = x
    # rcx = y
    
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12       # r12 = n
    mov %rsi, %r13      # r13 = tw
    mov %rdx, %r14      # r14 = x
    mov %rcx, %r15      # r15 = y
    
    # Calculate bits = log2(n)
    xor %r8, %r8        # r8 = bits
    mov $1, %r9         # r9 = 1
    cmp $1, %r12
    je .bit_loop_done
.bit_loop:
    cmp %r12, %r9
    jge .bit_loop_done
    shl $1, %r9
    inc %r8
    jmp .bit_loop
.bit_loop_done:
    # r8 = bits
    
    # Bit reversal permutation
    xor %r10, %r10      # r10 = i
.bit_reverse_loop:
    cmp %r12, %r10
    jge .bit_reverse_done
    
    # Calculate bit-reversed index r
    xor %r11, %r11      # r11 = r
    xor %rax, %rax      # rax = b
.bit_reverse_inner:
    cmp %r8, %rax
    jge .bit_reverse_inner_done
    
    # r |= ((i >> b) & 1) << (bits - 1 - b)
    mov %r10, %rbx
    movzx %al, %rcx     # rcx = b
    shr %cl, %rbx       # rbx = i >> b
    and $1, %rbx        # rbx = (i >> b) & 1
    
    mov %r8, %rcx
    sub %rax, %rcx
    dec %rcx             # rcx = bits - 1 - b
    shl %cl, %rbx       # rbx = ((i >> b) & 1) << (bits - 1 - b)
    or %rbx, %r11       # r |= ...
    
    inc %rax
    jmp .bit_reverse_inner
.bit_reverse_inner_done:
    
    # y[2*r] = x[2*i]; y[2*r+1] = x[2*i+1]
    mov %r10, %rax
    shl $4, %rax        # 2*i*8 = i*16
    movsd (%r14, %rax), %xmm0
    mov %r11, %rbx
    shl $4, %rbx        # 2*r*8 = r*16
    movsd %xmm0, (%r15, %rbx)
    
    movsd 8(%r14, %rax), %xmm0
    movsd %xmm0, 8(%r15, %rbx)
    
    inc %r10
    jmp .bit_reverse_loop
.bit_reverse_done:
    
    # FFT main loop
    mov $2, %r10        # len = 2
.len_loop:
    cmp %r12, %r10
    jg .len_loop_done
    
    # half = len / 2
    mov %r10, %r11
    shr $1, %r11        # r11 = half
    
    # step = n / len
    mov %r12, %rax
    xor %rdx, %rdx
    div %r10            # rax = n / len (step)
    mov %rax, %rbx      # rbx = step
    
    xor %r9, %r9        # s = 0
.s_loop:
    cmp %r12, %r9
    jge .s_loop_done
    
    xor %rax, %rax      # j = 0
.j_loop:
    cmp %r11, %rax
    jge .j_loop_done
    
    # wr = tw[2*j*step], wi = tw[2*j*step+1]
    mov %rax, %rcx
    imul %rbx, %rcx     # j*step
    shl $4, %rcx        # 2*j*step*8
    movsd (%r13, %rcx), %xmm0   # wr
    movsd 8(%r13, %rcx), %xmm1  # wi
    
    # a = y + 2*(s+j), b = y + 2*(s+j+half)
    mov %r9, %rcx
    add %rax, %rcx      # s+j
    shl $4, %rcx        # 2*(s+j)*8
    lea (%r15, %rcx), %rdx      # a
    
    mov %r11, %rsi
    shl $4, %rsi        # 2*half*8
    lea (%rdx, %rsi), %r8       # b = a + 2*half*8
    
    # tr = wr * b[0] - wi * b[1]
    # ti = wr * b[1] + wi * b[0]
    movsd (%r8), %xmm2             # b[0]
    movsd 8(%r8), %xmm3            # b[1]
    
    movsd %xmm0, %xmm4             # wr
    mulsd %xmm2, %xmm4             # wr * b[0]
    movsd %xmm1, %xmm5             # wi
    mulsd %xmm3, %xmm5             # wi * b[1]
    subsd %xmm5, %xmm4             # tr = wr*b[0] - wi*b[1]
    
    movsd %xmm0, %xmm5             # wr
    mulsd %xmm3, %xmm5             # wr * b[1]
    movsd %xmm1, %xmm6             # wi
    mulsd %xmm2, %xmm6             # wi * b[0]
    addsd %xmm6, %xmm5             # ti = wr*b[1] + wi*b[0]
    
    # b[0] = a[0] - tr
    # b[1] = a[1] - ti
    # a[0] = a[0] + tr
    # a[1] = a[1] + ti
    movsd (%rdx), %xmm2            # a[0]
    movsd 8(%rdx), %xmm3           # a[1]
    
    movsd %xmm2, %xmm6
    subsd %xmm4, %xmm6             # a[0] - tr
    movsd %xmm6, (%r8)
    
    movsd %xmm3, %xmm6
    subsd %xmm5, %xmm6             # a[1] - ti
    movsd %xmm6, 8(%r8)
    
    addsd %xmm4, %xmm2             # a[0] + tr
    movsd %xmm2, (%rdx)
    
    addsd %xmm5, %xmm3             # a[1] + ti
    movsd %xmm3, 8(%rdx)
    
    inc %rax
    jmp .j_loop
.j_loop_done:
    
    add %r10, %r9
    jmp .s_loop
.s_loop_done:
    
    shl $1, %r10
    jmp .len_loop
.len_loop_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $32, %rsp
    pop %rbp
    ret
