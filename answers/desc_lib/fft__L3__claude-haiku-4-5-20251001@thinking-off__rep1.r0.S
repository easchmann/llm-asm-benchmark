.globl fft

fft:
    # rdi = n
    # rsi = tw
    # rdx = x
    # rcx = y
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Handle n=1 case
    cmp $1, %rdi
    je .L_base_case
    
    # Save parameters
    mov %rdi, %r12          # n
    mov %rsi, %r13          # tw
    mov %rdx, %r14          # x
    mov %rcx, %r15          # y
    
    # Perform bit-reversal copy to output
    xor %rbx, %rbx          # j = 0
.L_bit_reverse:
    cmp %rbx, %r12
    jle .L_bit_reverse_done
    
    # Bit-reverse j
    mov %rbx, %rax
    xor %rcx, %rcx
    mov %r12, %r8
    dec %r8
    
    # Bit reversal loop
    xor %r9, %r9            # reversed = 0
    mov %r12, %r10
    shr %r10
.L_bit_reverse_loop:
    test %r10, %r10
    jz .L_bit_reverse_done_inner
    
    mov %rax, %r11
    and $1, %r11
    shl %r9
    or %r11, %r9
    shr %rax
    shr %r10
    jmp .L_bit_reverse_loop
    
.L_bit_reverse_done_inner:
    # Copy x[j] to y[bit_reverse(j)]
    mov %rbx, %rax
    shl $4, %rax            # j * 2 * 8 bytes
    mov %r9, %r10
    shl $4, %r10            # reversed * 2 * 8 bytes
    
    movsd (%r14, %rax), %xmm0
    movsd 8(%r14, %rax), %xmm1
    movsd %xmm0, (%r15, %r10)
    movsd %xmm1, 8(%r15, %r10)
    
    inc %rbx
    jmp .L_bit_reverse
    
.L_bit_reverse_done:
    # FFT computation with iterative approach
    mov $1, %r8             # stage size
    
.L_stage_loop:
    cmp %r12, %r8
    jge .L_fft_done
    
    mov %r8, %r9
    shl $1, %r9             # butterfly span = 2 * stage_size
    
    xor %r10, %r10          # group index
.L_group_loop:
    cmp %r12, %r10
    jge .L_stage_loop_next
    
    xor %r11, %r11          # butterfly index in group
.L_butterfly_loop:
    cmp %r8, %r11
    jge .L_group_loop_next
    
    # Compute indices
    mov %r10, %rax
    add %r11, %rax          # even index = group + butterfly
    mov %rax, %rbx
    add %r8, %rbx           # odd index = even + stage_size
    
    # Get twiddle factor: tw[butterfly * (n / (2*stage_size))]
    mov %r12, %rcx
    mov %r8, %rdx
    shl $1, %rdx
    xor %rdx, %rcx
    # rcx = n / (2 * stage_size)
    mov %r11, %r14
    imul %rcx, %r14         # r14 = butterfly * (n / span)
    
    # Load twiddle factor
    mov %r14, %rcx
    shl $4, %rcx
    movsd (%r13, %rcx), %xmm4   # tw real
    movsd 8(%r13, %rcx), %xmm5  # tw imag
    
    # Load odd element
    mov %rbx, %rcx
    shl $4, %rcx
    movsd (%r15, %rcx), %xmm2   # odd real
    movsd 8(%r15, %rcx), %xmm3  # odd imag
    
    # Multiply odd * twiddle
    movapd %xmm2, %xmm6
    mulsd %xmm4, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6         # real result
    
    movapd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    movapd %xmm3, %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7         # imag result
    
    # Load even element
    mov %rax, %rcx
    shl $4, %rcx
    movsd (%r15, %rcx), %xmm0   # even real
    movsd 8(%r15, %rcx), %xmm1  # even imag
    
    # Butterfly: even + odd*tw, even - odd*tw
    movapd %xmm0, %xmm2
    addsd %xmm6, %xmm2         # new even real
    movapd %xmm1, %xmm3
    addsd %xmm7, %xmm3         # new even imag
    
    movapd %xmm0, %xmm8
    subsd %xmm6, %xmm8         # new odd real
    movapd %xmm1, %xmm9
    subsd %xmm7, %xmm9         # new odd imag
    
    # Store results
    mov %rax, %rcx
    shl $4, %rcx
    movsd %xmm2, (%r15, %rcx)
    movsd %xmm3, 8(%r15, %rcx)
    
    mov %rbx, %rcx
    shl $4, %rcx
    movsd %xmm8, (%r15, %rcx)
    movsd %xmm9, 8(%r15, %rcx)
    
    inc %r11
    jmp .L_butterfly_loop
    
.L_group_loop_next:
    add %r9, %r10
    jmp .L_group_loop
    
.L_stage_loop_next:
    shl $1, %r8
    jmp .L_stage_loop
    
.L_fft_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.L_base_case:
    # n = 1: y[0] = x[0], y[1] = x[1]
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
