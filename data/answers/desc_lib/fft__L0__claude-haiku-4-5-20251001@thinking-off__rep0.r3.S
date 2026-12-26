.globl fft

.text
fft:
    # Arguments:
    # rdi = n
    # rsi = tw
    # rdx = x
    # rcx = y
    
    push %rbp
    mov %rsp, %rbp
    sub $16, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = tw
    mov %rdx, %r14        # r14 = x
    mov %rcx, %r15        # r15 = y
    
    # Calculate bits = log2(n)
    xor %r8, %r8          # r8 = bits
    mov $1, %r9           # r9 = 1 << bits
.bits_loop:
    cmp %r9, %r12
    jle .bits_done
    add $1, %r8
    shl $1, %r9
    jmp .bits_loop
    
.bits_done:
    # r8 = bits
    
    # First loop: bit-reverse copy
    xor %r10, %r10        # r10 = i
.first_loop:
    cmp %r10, %r12
    jge .first_done
    
    # Calculate bit-reversed index
    xor %r11, %r11        # r11 = r (result)
    mov %r10, %rax        # rax = i
    xor %rbx, %rbx        # rbx = b (bit counter)
    
.reverse_bit_loop:
    cmp %rbx, %r8
    jge .reverse_bit_done
    
    # Extract bit b from i
    mov %r10, %rcx
    mov %rbx, %cl
    shr %cl, %rcx
    and $1, %rcx
    
    # Position it at bits-1-b
    mov %r8, %rdx
    sub %rbx, %rdx
    dec %rdx              # rdx = bits - 1 - b
    mov %rdx, %rax
    mov %rcx, %rdx
    shl %cl, %rdx
    or %rdx, %r11
    
    # Restore i for next iteration
    mov %r10, %rcx
    inc %rbx
    jmp .reverse_bit_loop
    
.reverse_bit_done:
    # Copy x[2*i:2*i+2] to y[2*r:2*r+2]
    lea (%r14, %r10, 8), %rax    # rax = x + 8*i
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    
    lea (%r15, %r11, 8), %rbx    # rbx = y + 8*r
    movsd %xmm0, (%rbx)
    movsd %xmm1, 8(%rbx)
    
    inc %r10
    jmp .first_loop
    
.first_done:
    # FFT stages
    mov $2, %r10          # len = 2
    
.stage_loop:
    cmp %r10, %r12
    jg .stages_done
    
    mov %r10, %r11        # r11 = half = len / 2
    shr $1, %r11
    
    # step = n / len
    mov %r12, %rax
    xor %edx, %edx
    mov %r10, %rcx
    div %rcx              # rax = n / len
    mov %rax, %r9         # r9 = step
    
    # s loop
    xor %rax, %rax        # rax = s
.s_loop:
    cmp %rax, %r12
    jge .s_loop_done
    
    # j loop
    xor %rbx, %rbx        # rbx = j
.j_loop:
    cmp %rbx, %r11
    jge .j_loop_done
    
    # Compute twiddle factor indices: 2*j*step
    mov %rbx, %rcx
    imul %r9, %rcx        # rcx = j * step
    lea (%r13, %rcx, 8), %r8     # r8 = tw + 8*(j*step)
    
    # Load twiddle factors
    movsd (%r8), %xmm2           # xmm2 = wr
    movsd 8(%r8), %xmm3          # xmm3 = wi
    
    # Compute pointers: a = y + 8*(s+j), b = y + 8*(s+j+half)
    mov %rax, %rcx
    add %rbx, %rcx               # rcx = s + j
    lea (%r15, %rcx, 8), %rcx    # rcx = y + 8*(s+j) = a
    
    mov %rcx, %r8
    mov %r11, %rdx
    lea (%r8, %rdx, 8), %r8      # r8 = a + 8*half = b
    
    # Load b[0] and b[1]
    movsd (%r8), %xmm4           # xmm4 = b[0]
    movsd 8(%r8), %xmm5          # xmm5 = b[1]
    
    # Compute tr = wr*b[0] - wi*b[1]
    movsd %xmm4, %xmm0
    mulsd %xmm2, %xmm0           # xmm0 = wr * b[0]
    movsd %xmm5, %xmm1
    mulsd %xmm3, %xmm1           # xmm1 = wi * b[1]
    subsd %xmm1, %xmm0           # xmm0 = tr
    
    # Compute ti = wr*b[1] + wi*b[0]
    movsd %xmm5, %xmm1
    mulsd %xmm2, %xmm1           # xmm1 = wr * b[1]
    movsd %xmm4, %xmm6
    mulsd %xmm3, %xmm6           # xmm6 = wi * b[0]
    addsd %xmm6, %xmm1           # xmm1 = ti
    
    # Load a[0] and a[1]
    movsd (%rcx), %xmm4          # xmm4 = a[0]
    movsd 8(%rcx), %xmm5         # xmm5 = a[1]
    
    # Update a: a[0] = a[0] + tr, a[1] = a[1] + ti
    movsd %xmm4, %xmm6
    addsd %xmm0, %xmm6
    movsd %xmm6, (%rcx)
    
    movsd %xmm5, %xmm6
    addsd %xmm1, %xmm6
    movsd %xmm6, 8(%rcx)
    
    # Update b: b[0] = a[0] - tr, b[1] = a[1] - ti
    movsd %xmm4, %xmm6
    subsd %xmm0, %xmm6
    movsd %xmm6, (%r8)
    
    movsd %xmm5, %xmm6
    subsd %xmm1, %xmm6
    movsd %xmm6, 8(%r8)
    
    inc %rbx
    jmp .j_loop
    
.j_loop_done:
    add %r10, %rax
    jmp .s_loop
    
.s_loop_done:
    shl $1, %r10
    jmp .stage_loop
    
.stages_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $16, %rsp
    pop %rbp
    ret
