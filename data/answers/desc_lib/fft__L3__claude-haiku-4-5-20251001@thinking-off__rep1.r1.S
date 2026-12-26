.globl fft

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
    
    # Compute bit-reversed index
    mov %rbx, %rax          # j
    xor %r8, %r8            # reversed = 0
    mov %r12, %r9
    dec %r9                 # r9 = n-1 (for mask)
    mov %r12, %r10
    shr %r10                # r10 = n/2
    
.L_bit_rev_inner:
    test %r10, %r10
    jz .L_bit_rev_done
    
    mov %rax, %r11
    and $1, %r11
    shl %r8
    or %r11, %r8
    shr %rax
    shr %r10
    jmp .L_bit_rev_inner
    
.L_bit_rev_done:
    # Copy x[j] to y[bit_reverse(j)]
    mov %rbx, %rax
    shl $4, %rax            # j * 16 bytes (2 doubles)
    mov %r8, %r10
    shl $4, %r10            # reversed * 16 bytes
    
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
    
    # Calculate stride for twiddle factors: n / span
    mov %r12, %r10
    xor %rdx, %rdx
    mov %r9, %rax
    div %rax, %r10
    # For division: we need n / (2*stage_size)
    mov %r12, %rax
    xor %rdx, %rdx
    mov %r9, %r10
    div %r10
    mov %rax, %r10          # r10 = stride for twiddle indices
    
    xor %r11, %r11          # group index
.L_group_loop:
    cmp %r12, %r11
    jge .L_stage_loop_next
    
    xor %rbx, %rbx          # butterfly index in group
.L_butterfly_loop:
    cmp %r8, %rbx
    jge .L_group_loop_next_inner
    
    # Compute indices
    mov %r11, %rax
    add %rbx, %rax          # even index = group + butterfly
    mov %rax, %rcx
    add %r8, %rcx           # odd index = even + stage_size
    
    # Get twiddle factor index: butterfly * stride
    mov %rbx, %rdx
    imul %r10, %rdx         # rdx = butterfly * stride
    
    # Load twiddle factor
    mov %rdx, %rax
    shl $4, %rax            # multiply by 16
    movsd (%r13, %rax), %xmm4   # tw real
    movsd 8(%r13, %rax), %xmm5  # tw imag
    
    # Load odd element
    mov %rcx, %rax
    shl $4, %rax
    movsd (%r15, %rax), %xmm2   # odd real
    movsd 8(%r15, %rax), %xmm3  # odd imag
    
    # Multiply odd * twiddle: (a + bi) * (c + di) = (ac - bd) + (ad + bc)i
    movapd %xmm2, %xmm6
    mulsd %xmm4, %xmm6     # a*c
    movapd %xmm3, %xmm7
    mulsd %xmm5, %xmm7     # b*d
    subsd %xmm7, %xmm6     # ac - bd (real)
    
    movapd %xmm2, %xmm7
    mulsd %xmm5, %xmm7     # a*d
    movapd %xmm3, %xmm8
    mulsd %xmm4, %xmm8     # b*c
    addsd %xmm8, %xmm7     # ad + bc (imag)
    
    # Load even element
    mov %r11, %rax
    add %rbx, %rax
    shl $4, %rax
    movsd (%r15, %rax), %xmm0   # even real
    movsd 8(%r15, %rax), %xmm1  # even imag
    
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
    mov %r11, %rax
    add %rbx, %rax
    shl $4, %rax
    movsd %xmm2, (%r15, %rax)
    movsd %xmm3, 8(%r15, %rax)
    
    mov %rcx, %rax
    shl $4, %rax
    movsd %xmm8, (%r15, %rax)
    movsd %xmm9, 8(%r15, %rax)
    
    inc %rbx
    jmp .L_butterfly_loop
    
.L_group_loop_next_inner:
    add %r9, %r11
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
    add $32, %rsp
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
    add $32, %rsp
    pop %rbp
    ret
