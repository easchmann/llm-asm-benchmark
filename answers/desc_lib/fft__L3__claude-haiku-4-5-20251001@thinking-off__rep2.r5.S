.globl fft

fft:
    # rdi = n
    # rsi = tw (twiddle factors)
    # rdx = x (input)
    # rcx = y (output)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    mov %rdi, %r12         # r12 = n
    mov %rsi, %r13         # r13 = tw
    mov %rdx, %r14         # r14 = x
    mov %rcx, %r15         # r15 = y
    
    # Handle n=1 case
    cmp $1, %r12
    je .L_n1
    
    # Bit-reversal permutation
    xor %r8, %r8           # r8 = j (source index)
    
.L_bitrev_loop:
    cmp %r12, %r8
    jge .L_bitrev_done
    
    # Compute bit length (log2(n))
    mov %r12, %rax
    xor %r9b, %r9b         # r9b = bit count
.L_find_bitlen:
    shr %rax
    je .L_bitlen_found
    inc %r9b
    jmp .L_find_bitlen
    
.L_bitlen_found:
    movzx %r9b, %r9        # r9 = number of bits
    
    # Compute bit-reversed index of r8
    mov %r8, %rax
    xor %r10, %r10         # r10 = reversed index
    mov %r9, %r11          # r11 = bit counter
    
.L_bitrev_calc:
    test %r11, %r11
    jz .L_bitrev_calc_done
    mov %rax, %rbx
    and $1, %rbx
    shl %r10
    or %rbx, %r10
    shr %rax
    dec %r11
    jmp .L_bitrev_calc
    
.L_bitrev_calc_done:
    # Copy x[j] to y[reversed(j)]
    mov %r8, %rax
    shl $4, %rax           # rax = j * 16
    mov %r10, %rbx
    shl $4, %rbx           # rbx = reversed(j) * 16
    
    vmovsd (%r14,%rax), %xmm0
    vmovsd 8(%r14,%rax), %xmm1
    vmovsd %xmm0, (%r15,%rbx)
    vmovsd %xmm1, 8(%r15,%rbx)
    
    inc %r8
    jmp .L_bitrev_loop
    
.L_bitrev_done:
    # FFT stages (Cooley-Tukey)
    mov $1, %r8            # r8 = m (butterfly span)
    
.L_stage_loop:
    cmp %r12, %r8
    jge .L_fft_done
    
    mov %r8, %r9
    shr $1, %r9            # r9 = mh = m/2
    
    # For each starting position k
    xor %r10, %r10         # r10 = k
    
.L_k_loop:
    cmp %r12, %r10
    jge .L_stage_done
    
    # For each butterfly pair j in this group
    xor %r11, %r11         # r11 = j
    
.L_j_loop:
    cmp %r9, %r11
    jge .L_k_loop_next
    
    # Indices
    mov %r10, %rbx
    add %r11, %rbx         # rbx = t = k + j
    mov %rbx, %rcx
    add %r9, %rcx          # rcx = t + mh
    
    # Twiddle factor index: j * (n / m)
    mov %r12, %rax
    xor %edx, %edx
    div %r8                # rax = n/m
    imul %r11, %rax        # rax = j * (n/m)
    
    # Load twiddle factor tw[j * (n/m)]
    mov %rax, %rdx
    shl $4, %rdx
    vmovsd (%r13,%rdx), %xmm4
    vmovsd 8(%r13,%rdx), %xmm5
    
    # Load y[t]
    mov %rbx, %rax
    shl $4, %rax
    vmovsd (%r15,%rax), %xmm0
    vmovsd 8(%r15,%rax), %xmm1
    
    # Load y[t+mh]
    mov %rcx, %rax
    shl $4, %rax
    vmovsd (%r15,%rax), %xmm2
    vmovsd 8(%r15,%rax), %xmm3
    
    # Save y[t] on stack
    movsd %xmm0, -32(%rbp)
    movsd %xmm1, -24(%rbp)
    
    # Multiply y[t+mh] by twiddle: (a+bi)(c+di) = ac-bd + (ad+bc)i
    # xmm2 = a, xmm3 = b, xmm4 = c, xmm5 = d
    vmovapd %xmm2, %xmm6
    vmulsd %xmm4, %xmm6, %xmm6     # a*c
    vmovapd %xmm3, %xmm7
    vmulsd %xmm5, %xmm7, %xmm7     # b*d
    vsubsd %xmm7, %xmm6, %xmm6     # ac - bd (real)
    
    vmulsd %xmm5, %xmm2, %xmm7     # a*d
    vmulsd %xmm4, %xmm3, %xmm8     # b*c
    vaddsd %xmm8, %xmm7, %xmm7     # ad + bc (imag)
    
    # Butterfly
    movsd -32(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    
    vmovapd %xmm0, %xmm9
    vmovapd %xmm1, %xmm10
    
    vaddsd %xmm6, %xmm0, %xmm0     # y[t].re = y[t].re + (tw*y[t+mh]).re
    vaddsd %xmm7, %xmm1, %xmm1     # y[t].im = y[t].im + (tw*y[t+mh]).im
    
    vsubsd %xmm6, %xmm9, %xmm2     # y[t+mh].re = y[t].re - (tw*y[t+mh]).re
    vsubsd %xmm7, %xmm10, %xmm3    # y[t+mh].im = y[t].im - (tw*y[t+mh]).im
    
    # Store results
    mov %rbx, %rax
    shl $4, %rax
    vmovsd %xmm0, (%r15,%rax)
    vmovsd %xmm1, 8(%r15,%rax)
    
    mov %rcx, %rax
    shl $4, %rax
    vmovsd %xmm2, (%r15,%rax)
    vmovsd %xmm3, 8(%r15,%rax)
    
    inc %r11
    jmp .L_j_loop
    
.L_k_loop_next:
    add %r8, %r10
    jmp .L_k_loop
    
.L_stage_done:
    shl $1, %r8
    jmp .L_stage_loop
    
.L_fft_done:
    jmp .L_exit
    
.L_n1:
    vmovsd (%r14), %xmm0
    vmovsd %xmm0, (%r15)
    vmovsd 8(%r14), %xmm0
    vmovsd %xmm0, 8(%r15)
    
.L_exit:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
