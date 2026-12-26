.globl fft

.section .text
fft:
    # Arguments: rdi = n, rsi = tw, rdx = x, rcx = y
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    # Save arguments on stack
    mov %rdi, -40(%rbp)     # n
    mov %rsi, -48(%rbp)     # tw
    mov %rdx, -56(%rbp)     # x
    mov %rcx, -64(%rbp)     # y
    
    # Handle base case n=1
    cmp $1, %rdi
    jne .Ln_gt_1
    
    # Copy x[0] to y[0]
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    jmp .Ldone
    
.Ln_gt_1:
    # Perform bit-reversal permutation
    xor %r12, %r12          # j counter
    
.Lbit_reverse_loop:
    cmp %r12, %rdi
    jle .Lbit_reverse_done
    
    # Compute bit-reversed index of j
    mov %r12, %r13
    xor %r14, %r14          # bit-reversed result
    mov %rdi, %r15
    dec %r15                # r15 = n - 1 (number of bits - 1)
    mov $0, %r8
    
.Lbit_reverse_bits:
    cmp %r15, %r8
    jg .Lbit_reverse_bits_done
    
    # Check if bit is set in r13
    mov %r13, %r9
    shr %cl, %r9
    mov %r8, %rcx
    shr %cl, %r9
    and $1, %r9
    
    # Set bit in r14 if needed
    mov $1, %r10
    mov %r15, %rcx
    sub %r8, %rcx
    shl %cl, %r10
    imul %r9, %r10
    or %r10, %r14
    
    inc %r8
    jmp .Lbit_reverse_bits
    
.Lbit_reverse_bits_done:
    # Copy x[j] to y[bit_reverse(j)]
    mov %r12, %rax
    shl $3, %rax
    mov (%rdx, %rax), %r8
    mov 8(%rdx, %rax), %r9
    
    mov %r14, %rax
    shl $3, %rax
    mov %r8, (%rcx, %rax)
    mov %r9, 8(%rcx, %rax)
    
    inc %r12
    jmp .Lbit_reverse_loop
    
.Lbit_reverse_done:
    # Main FFT computation - stages
    mov $1, %r12            # stage_size = 2^s
    
.Lstage_loop:
    cmp %rdi, %r12
    jge .Lstages_done
    
    # m = 2 * stage_size
    mov %r12, %r13
    shl $1, %r13
    mov %r13, -72(%rbp)     # save m
    
    # For each starting position
    xor %r14, %r14          # k = 0
    
.Lgroup_loop:
    cmp %rdi, %r14
    jge .Lgroups_done
    
    # For each butterfly in this group
    xor %r15, %r15          # j = 0
    
.Lbutterfly_loop:
    cmp %r12, %r15
    jge .Lbutterflies_done
    
    # Indices: t = k + j, u = k + j + stage_size
    mov %r14, %r8
    add %r15, %r8           # t = k + j
    mov %r8, %r9
    add %r12, %r9           # u = k + j + stage_size
    
    # Twiddle index = (k / stage_size) * stage_size + j
    # But simpler: for butterfly at (k,j), twiddle index = j * (n / (2*stage_size))
    mov %rdi, %r10
    shr $1, %r10
    mov %r12, %rax
    cqo
    idiv %rax
    mov %r15, %rax
    imul %r10, %rax         # twiddle index
    
    # Load y[t] and y[u]
    mov %r8, %r10
    shl $3, %r10
    movsd (%rcx, %r10), %xmm0      # real part of y[t]
    movsd 8(%rcx, %r10), %xmm1     # imag part of y[t]
    
    mov %r9, %r10
    shl $3, %r10
    movsd (%rcx, %r10), %xmm2      # real part of y[u]
    movsd 8(%rcx, %r10), %xmm3     # imag part of y[u]
    
    # Load twiddle factor tw[twiddle_index]
    mov %rax, %r10
    shl $3, %r10
    movsd (%rsi, %r10), %xmm4      # real part of twiddle
    movsd 8(%rsi, %r10), %xmm5     # imag part of twiddle
    
    # Complex multiply: (a + bi) * (c + di) = (ac - bd) + (ad + bc)i
    movsd %xmm2, %xmm6
    movsd %xmm3, %xmm7
    
    mulsd %xmm4, %xmm6             # a*c
    mulsd %xmm5, %xmm7             # b*d
    subsd %xmm7, %xmm6             # ac - bd (real)
    
    movsd %xmm2, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm5, %xmm7             # a*d
    mulsd %xmm4, %xmm8             # b*c
    addsd %xmm8, %xmm7             # ad + bc (imag)
    
    # y[u] = y[t] - result
    movsd %xmm0, %xmm8
    movsd %xmm1, %xmm9
    subsd %xmm6, %xmm8
    subsd %xmm7, %xmm9
    
    mov %r9, %r10
    shl $3, %r10
    movsd %xmm8, (%rcx, %r10)
    movsd %xmm9, 8(%rcx, %r10)
    
    # y[t] = y[t] + result
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm1
    
    mov %r8, %r10
    shl $3, %r10
    movsd %xmm0, (%rcx, %r10)
    movsd %xmm1, 8(%rcx, %r10)
    
    inc %r15
    jmp .Lbutterfly_loop
    
.Lbutterflies_done:
    mov -72(%rbp), %r13
    add %r13, %r14
    jmp .Lgroup_loop
    
.Lgroups_done:
    shl $1, %r12
    jmp .Lstage_loop
    
.Lstages_done:
.Ldone:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
