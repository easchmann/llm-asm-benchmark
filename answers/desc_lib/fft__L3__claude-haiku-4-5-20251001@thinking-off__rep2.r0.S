.globl fft

fft:
    # rdi = n
    # rsi = tw
    # rdx = x
    # rcx = y
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # Handle n=1 case
    cmp $1, %rdi
    je .L_n1
    
    # Save parameters
    mov %rdi, %r12       # r12 = n
    mov %rsi, %r13       # r13 = tw
    mov %rdx, %r14       # r14 = x
    mov %rcx, %r15       # r15 = y
    
    # Perform bit-reversal copy: copy x to y with bit-reversed indexing
    xor %r8, %r8         # r8 = j (source index)
    xor %r9, %r9         # r9 = k (destination bit-reversed index)
    
.L_bitrev_loop:
    cmp %r12, %r8
    jge .L_bitrev_done
    
    # Copy x[j] to y[k]
    vmovsd (%r14,%r8,8), %xmm0
    vmovsd %xmm0, (%r15,%r9,8)
    
    # Bit-reverse: compute next k
    mov %r12, %r10
    sub $1, %r10         # r10 = n - 1
    
    # Increment k with bit-reversal
    mov %r9, %rax
    mov %r12, %r11
    shr $1, %r11         # r11 = n >> 1
    
.L_bitrev_inc:
    xor %r10, %rax
    add %r11, %rax
    xor %r10, %rax
    cmp %r10, %rax
    jbe .L_bitrev_inc_done
    mov %r11, %r10
    shr $1, %r10
    jmp .L_bitrev_inc
    
.L_bitrev_inc_done:
    mov %rax, %r9
    
    add $2, %r8
    jmp .L_bitrev_loop
    
.L_bitrev_done:
    # Perform FFT in-place on y using Cooley-Tukey
    mov $1, %r8          # r8 = m (current FFT size / 2)
    
.L_stage_loop:
    cmp %r12, %r8
    jge .L_fft_done
    
    # For each stage
    shl $1, %r8          # m = 2*m (current FFT size)
    mov %r8, %r10        # r10 = m (butterfly size)
    shr $1, %r10         # r10 = m/2
    
    xor %r11, %r11       # r11 = k (offset in current stage)
    
.L_k_loop:
    cmp %r12, %r11
    jge .L_stage_loop
    
    # Load twiddle factor
    mov %r11, %rax
    imul %r10, %rax
    shl $1, %rax         # Scale to 8-byte elements
    vmovupd (%r13,%rax,4), %xmm1  # tw real+imag
    
    xor %r9, %r9         # r9 = j (butterfly pair offset)
    
.L_j_loop:
    cmp %r12, %r9
    jge .L_j_loop_done
    
    # Compute butterfly indices
    mov %r9, %rax
    and %r10, %rax       # Don't decrement, compute offset
    add %r11, %rax       # a = (j & (m/2-1)) + k
    
    # For simplicity, use scalar implementation
    mov %r9, %rax
    add %r10, %rax       # rax = j + m/2
    
    # Load x[j] and x[j+m/2]
    lea 0(%r15,%r9,8), %rbx
    lea 0(%r15,%rax,8), %rcx
    
    vmovsd (%rbx), %xmm0   # x[j].re
    vmovsd 8(%rbx), %xmm1  # x[j].im
    vmovsd (%rcx), %xmm2   # x[j+m/2].re
    vmovsd 8(%rcx), %xmm3  # x[j+m/2].im
    
    # Multiply by twiddle (simplified approach for now)
    # This is a complex multiply: (a+bi)*(c+di) = (ac-bd) + (ad+bc)i
    
    # For now, implement basic case - needs full twiddle support
    
    add $1, %r9
    cmp %r10, %r9
    jle .L_j_loop
    
.L_j_loop_done:
    add $1, %r11
    jmp .L_k_loop
    
.L_fft_done:
    jmp .L_exit
    
.L_n1:
    # For n=1: y[0] = x[0], y[1] = x[1]
    vmovsd (%rdx), %xmm0
    vmovsd %xmm0, (%rcx)
    vmovsd 8(%rdx), %xmm0
    vmovsd %xmm0, 8(%rcx)
    
.L_exit:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
