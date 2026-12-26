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
    
    # Save parameters
    mov %rdi, %r12       # r12 = n
    mov %rsi, %r13       # r13 = tw
    mov %rdx, %r14       # r14 = x
    mov %rcx, %r15       # r15 = y
    
    # Handle n=1 case
    cmp $1, %r12
    je .L_n1
    
    # Bit-reversal permutation: copy x to y with bit-reversed indices
    xor %r8, %r8         # r8 = j (source index)
    
.L_bitrev_loop:
    cmp %r12, %r8
    jge .L_bitrev_done
    
    # Compute bit-reversed index of r8
    mov %r8, %r9         # r9 = j
    mov %r12, %r10
    dec %r10             # r10 = n - 1
    xor %r11, %r11       # r11 = reversed index
    
    # Bit-reverse algorithm
.L_bitrev_calc:
    test %r9, %r9
    jz .L_bitrev_calc_done
    mov %r9, %rax
    and $1, %rax
    shl %r11
    or %rax, %r11
    shr %r9
    jmp .L_bitrev_calc
    
.L_bitrev_calc_done:
    # Copy x[j] to y[reversed(j)]
    mov %r8, %rax
    shl $3, %rax         # rax = j * 8 (for real part)
    mov %r11, %rbx
    shl $3, %rbx         # rbx = reversed(j) * 8
    
    vmovsd (%r14,%rax), %xmm0      # x[j].re
    vmovsd 8(%r14,%rax), %xmm1    # x[j].im
    vmovsd %xmm0, (%r15,%rbx)
    vmovsd %xmm1, 8(%r15,%rbx)
    
    inc %r8
    jmp .L_bitrev_loop
    
.L_bitrev_done:
    # FFT stages (Cooley-Tukey)
    mov $1, %r8          # r8 = s (stage number, 0-indexed virtually; m = 2^(s+1))
    
.L_stage_loop:
    mov $1, %rax
    shl %cl, %rax        # Check if 2^s >= n
    cmp %r12, %rax
    jge .L_fft_done
    
    # m = 2^(s+1) = current butterfly span
    mov $1, %r9
    mov %r8, %rcx
    inc %rcx
    shl %cl, %r9         # r9 = m = 2^(s+1)
    
    # For each starting position k
    xor %r10, %r10       # r10 = k
    
.L_k_loop:
    cmp %r12, %r10
    jge .L_stage_done
    
    # For each butterfly pair j in this group
    xor %r11, %r11       # r11 = j (within group, 0 to m/2-1)
    
.L_j_loop:
    mov %r9, %rax
    shr $1, %rax         # m/2
    cmp %rax, %r11
    jge .L_j_loop_done
    
    # Compute indices
    mov %r10, %rbx
    add %r11, %rbx       # rbx = t = k + j (first element)
    mov %rbx, %rcx
    add %rax, %rcx       # rcx = t + m/2 (second element, paired)
    
    # Load twiddle factor: tw[j * n / m]
    mov %r11, %rdx
    mov %r12, %rsi
    xor %rdx, %rdx
    mov %r11, %rdx
    mov %r9, %rax
    mov %r12, %rsi
    xor %rdx, %rdx
    mov %r11, %rdx
    
    # tw index = j * (n / m) = j * 2^(s - 1) but m = 2^(s+1)
    # Actually: tw_index = j * (n/m) where m = current_butterfly_size
    # Since twiddles are pre-computed for n/2 complex numbers
    mov %r11, %rdx
    mov %r12, %rax
    xor %rdx, %rdx
    mov %r11, %rdx
    
    # Simpler: tw_index = j * (n / m)
    mov %r9, %rax
    mov %r12, %rsi
    xor %edx, %edx
    div %r9              # rax = n/m, but we need j*(n/m)
    mov %r11, %rdx
    imul %rax, %rdx      # rdx = j * (n/m)
    
    # Load twiddle factor
    mov %rdx, %rax
    shl $3, %rax         # Offset in bytes (2 doubles per complex)
    vmovsd (%r13,%rax), %xmm4      # tw.re
    vmovsd 8(%r13,%rax), %xmm5    # tw.im
    
    # Load y[t] and y[t + m/2]
    mov %rbx, %rax
    shl $3, %rax
    vmovsd (%r15,%rax), %xmm0     # y[t].re
    vmovsd 8(%r15,%rax), %xmm1    # y[t].im
    
    mov %rcx, %rax
    shl $3, %rax
    vmovsd (%r15,%rax), %xmm2     # y[t+m/2].re
    vmovsd 8(%r15,%rax), %xmm3    # y[t+m/2].im
    
    # Multiply y[t+m/2] by twiddle: (a+bi)(c+di) = ac-bd + (ad+bc)i
    movsd %xmm2, -16(%rsp)        # temp storage for original values
    movsd %xmm3, -8(%rsp)
    
    vmulsd %xmm2, %xmm4, %xmm6    # a*c
    vmulsd %xmm3, %xmm5, %xmm7    # b*d
    vsubsd %xmm7, %xmm6, %xmm6    # ac - bd (real)
    
    vmulsd -16(%rsp), %xmm5, %xmm7 # a*d
    vmulsd -8(%rsp), %xmm4, %xmm8  # b*c
    vaddsd %xmm8, %xmm7, %xmm7    # ad + bc (imag)
    
    # Butterfly: y[t] = y[t] + tw*y[t+m/2], y[t+m/2] = y[t] - tw*y[t+m/2]
    movsd %xmm0, -16(%rsp)
    movsd %xmm1, -8(%rsp)
    
    vaddsd %xmm6, %xmm0, %xmm0    # y[t].re = y[t].re + (tw*y[t+m/2]).re
    vaddsd %xmm7, %xmm1, %xmm1    # y[t].im = y[t].im + (tw*y[t+m/2]).im
    
    vsubsd %xmm6, -16(%rsp), %xmm2 # y[t+m/2].re = old_y[t].re - (tw*y[t+m/2]).re
    vsubsd %xmm7, -8(%rsp), %xmm3  # y[t+m/2].im = old_y[t].im - (tw*y[t+m/2]).im
    
    # Store results
    mov %rbx, %rax
    shl $3, %rax
    vmovsd %xmm0, (%r15,%rax)
    vmovsd %xmm1, 8(%r15,%rax)
    
    mov %rcx, %rax
    shl $3, %rax
    vmovsd %xmm2, (%r15,%rax)
    vmovsd %xmm3, 8(%r15,%rax)
    
    inc %r11
    jmp .L_j_loop
    
.L_j_loop_done:
    add %r9, %r10
    jmp .L_k_loop
    
.L_stage_done:
    inc %r8
    jmp .L_stage_loop
    
.L_fft_done:
    jmp .L_exit
    
.L_n1:
    # For n=1: y[0] = x[0], y[1] = x[1]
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
