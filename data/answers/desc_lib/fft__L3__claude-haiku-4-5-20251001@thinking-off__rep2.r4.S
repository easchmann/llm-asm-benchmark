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
    sub $32, %rsp          # Allocate stack space for local variables
    
    # Save parameters
    mov %rdi, %r12         # r12 = n
    mov %rsi, %r13         # r13 = tw
    mov %rdx, %r14         # r14 = x
    mov %rcx, %r15         # r15 = y
    
    # Handle n=1 case
    cmp $1, %r12
    je .L_n1
    
    # Bit-reversal permutation: copy x to y with bit-reversed indices
    xor %r8, %r8           # r8 = j (source index)
    
.L_bitrev_loop:
    cmp %r12, %r8
    jge .L_bitrev_done
    
    # Compute bit-reversed index of r8
    mov %r8, %r9           # r9 = j
    xor %r11, %r11         # r11 = reversed index
    mov %r12, %r10
    dec %r10               # r10 = bit counter
    
    # Find the bit length
    mov %r12, %rax
    xor %r8b, %r8b         # bit counter
.L_find_bitlen:
    shr %rax
    je .L_bitlen_done
    inc %r8b
    jmp .L_find_bitlen
    
.L_bitlen_done:
    movzx %r8b, %r10       # r10 = number of bits
    
    # Bit-reverse algorithm
    xor %r11, %r11         # r11 = reversed index
    mov %r9, %rax          # rax = original index
.L_bitrev_calc:
    test %r10, %r10
    jz .L_bitrev_calc_done
    mov %rax, %rbx
    and $1, %rbx
    shl %r11
    or %rbx, %r11
    shr %rax
    dec %r10
    jmp .L_bitrev_calc
    
.L_bitrev_calc_done:
    # Copy x[j] to y[reversed(j)]
    mov %r8, %rax
    shl $4, %rax           # rax = j * 16 (2 doubles per complex)
    mov %r11, %rbx
    shl $4, %rbx           # rbx = reversed(j) * 16
    
    vmovsd (%r14,%rax), %xmm0      # x[j].re
    vmovsd 8(%r14,%rax), %xmm1     # x[j].im
    vmovsd %xmm0, (%r15,%rbx)
    vmovsd %xmm1, 8(%r15,%rbx)
    
    inc %r8
    jmp .L_bitrev_loop
    
.L_bitrev_done:
    # FFT stages (Cooley-Tukey)
    mov $1, %r8            # r8 = m (butterfly span, starts at 1, doubles each stage)
    
.L_stage_loop:
    cmp %r12, %r8
    jge .L_fft_done
    
    # m = r8 (current butterfly span)
    # mh = m/2
    mov %r8, %r9
    shr $1, %r9            # r9 = mh = m/2
    
    # For each starting position k = 0, m, 2m, ...
    xor %r10, %r10         # r10 = k
    
.L_k_loop:
    cmp %r12, %r10
    jge .L_stage_done
    
    # For each butterfly pair j in this group: j = 0, 1, ..., mh-1
    xor %r11, %r11         # r11 = j (within group)
    
.L_j_loop:
    cmp %r9, %r11
    jge .L_j_loop_done
    
    # Compute indices
    mov %r10, %rbx
    add %r11, %rbx         # rbx = t = k + j (first element index)
    mov %rbx, %rcx
    add %r9, %rcx          # rcx = t + mh (second element index)
    
    # Compute tw index = j * (n / m)
    mov %r12, %rax
    xor %edx, %edx
    div %r8                # rax = n/m
    imul %r11, %rax        # rax = j * (n/m)
    
    # Load twiddle factor tw[j * (n/m)]
    mov %rax, %rdx
    shl $4, %rdx           # rdx offset in bytes (2 doubles per complex)
    vmovsd (%r13,%rdx), %xmm4      # tw.re
    vmovsd 8(%r13,%rdx), %xmm5     # tw.im
    
    # Load y[t] and y[t + mh]
    mov %rbx, %rax
    shl $4, %rax
    vmovsd (%r15,%rax), %xmm0      # y[t].re
    vmovsd 8(%r15,%rax), %xmm1     # y[t].im
    
    mov %rcx, %rax
    shl $4, %rax
    vmovsd (%r15,%rax), %xmm2      # y[t+mh].re
    vmovsd 8(%r15,%rax), %xmm3     # y[t+mh].im
    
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
    
    # Butterfly: y[t] = y[t] + tw*y[t+mh], y[t+mh] = y[t] - tw*y[t+mh]
    movsd -32(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    
    vmovapd %xmm0, %xmm9
    vaddsd %xmm6, %xmm0, %xmm0     # y[t].re = y[t].re + (tw*y[t+mh]).re
    vaddsd %xmm7, %xmm1, %xmm1     # y[t].im = y[t].im + (tw*y[t+mh]).im
    
    vsubsd %xmm6, %xmm9, %xmm2     # y[t+mh].re = y[t].re - (tw*y[t+mh]).re
    movsd -24(%rbp), %xmm3
    vsubsd %xmm7, %xmm3, %xmm3     # y[t+mh].im = y[t].im - (tw*y[t+mh]).im
    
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
    
.L_j_loop_done:
    add %r8, %r10
    jmp .L_k_loop
    
.L_stage_done:
    shl $1, %r8             # m = m * 2 for next stage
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
