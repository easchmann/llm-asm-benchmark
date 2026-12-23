.globl fft

.section .text
fft:
    # Arguments: rdi = n, rsi = tw, rdx = x, rcx = y
    # We implement a Cooley-Tukey FFT using a recursive approach with
    # iterative implementation using bit-reversal and in-place computation
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $80, %rsp
    
    # Save arguments
    mov %rdi, -8(%rbp)      # n
    mov %rsi, -16(%rbp)     # tw
    mov %rdx, -24(%rbp)     # x
    mov %rcx, -32(%rbp)     # y
    
    # Handle base case n=1
    cmp $1, %rdi
    jne .Ln_gt_1
    
    # Copy x[0] to y[0]
    mov (%rdx), %r8
    mov 8(%rdx), %r9
    mov %r8, (%rcx)
    mov %r9, 8(%rcx)
    jmp .Ldone
    
.Ln_gt_1:
    # Perform FFT using Cooley-Tukey algorithm
    # Stage 1: Copy input to output with bit-reversal
    xor %r12, %r12          # bit-reversed index
    xor %r13, %r13          # j counter
    
.Lbit_reverse_loop:
    cmp %r13, %rdi
    jle .Lbit_reverse_done
    
    # Compute bit-reversed index
    mov %r13, %r14
    xor %r12, %r12
    mov $0, %r15
    
.Lbit_reverse_inner:
    cmp %rdi, %r15
    jge .Lbit_reverse_inner_done
    
    mov %r14, %rax
    and $1, %rax
    mov %r12, %rbx
    shl $1, %rbx
    or %rax, %rbx
    mov %rbx, %r12
    
    shr $1, %r14
    inc %r15
    jmp .Lbit_reverse_inner
    
.Lbit_reverse_inner_done:
    # Copy x[j] to y[bit_reverse(j)]
    mov %r13, %rax
    shl $4, %rax
    add %rdx, %rax
    movupd (%rax), %xmm0
    
    mov %r12, %rax
    shl $4, %rax
    add %rcx, %rax
    movupd %xmm0, (%rax)
    
    inc %r13
    jmp .Lbit_reverse_loop
    
.Lbit_reverse_done:
    # Main FFT loop with stages
    mov $1, %r12            # stage size (2^stage)
    
.Lstage_loop:
    cmp %rdi, %r12
    jge .Lstages_done
    
    # For each stage
    shl $1, %r12            # m = 2 * stage_size
    mov %r12, %r13
    shr $1, %r13            # half_m = m / 2
    
    xor %r14, %r14          # k = 0 (group counter)
    
.Lgroup_loop:
    cmp %rdi, %r14
    jge .Lgroups_done
    
    # For each group
    xor %r15, %r15          # j = 0 (butterfly counter)
    
.Lbutterfly_loop:
    cmp %r13, %r15
    jge .Lbutterflies_done
    
    # Butterfly operation
    # Compute indices
    mov %r14, %r8
    add %r15, %r8           # t = k + j
    mov %r8, %r9
    add %r13, %r9           # u = k + j + half_m
    
    # Load twiddle factor tw[k*j/half_m]
    mov %r14, %r10
    imul %r15, %r10
    cqo
    idiv %r13               # divide by half_m
    mov %rax, %r10          # twiddle index
    
    # Load y[t]
    mov %r8, %rax
    shl $4, %rax
    add %rcx, %rax
    movupd (%rax), %xmm0    # y[t]
    
    # Load y[u]
    mov %r9, %rax
    shl $4, %rax
    add %rcx, %rax
    movupd (%rax), %xmm1    # y[u]
    
    # Load twiddle factor
    mov %r10, %rax
    shl $4, %rax
    add %rsi, %rax
    movupd (%rax), %xmm2    # tw[twiddle_index]
    
    # Complex multiply: y[u] *= tw
    # (a + bi) * (c + di) = (ac - bd) + (ad + bc)i
    movapd %xmm1, %xmm3
    movapd %xmm1, %xmm4
    
    shufpd $1, %xmm3, %xmm3
    mulpd %xmm2, %xmm1
    mulpd %xmm2, %xmm4
    shufpd $1, %xmm2, %xmm2
    mulpd %xmm2, %xmm3
    
    subpd %xmm3, %xmm1
    
    movapd %xmm4, %xmm2
    shufpd $1, %xmm2, %xmm2
    addpd %xmm2, %xmm1
    
    # Butterfly: y[u] = y[t] - result
    movapd %xmm0, %xmm2
    subpd %xmm1, %xmm2
    
    mov %r9, %rax
    shl $4, %rax
    add %rcx, %rax
    movupd %xmm2, (%rax)
    
    # y[t] = y[t] + result
    addpd %xmm1, %xmm0
    mov %r8, %rax
    shl $4, %rax
    add %rcx, %rax
    movupd %xmm0, (%rax)
    
    inc %r15
    jmp .Lbutterfly_loop
    
.Lbutterflies_done:
    add %r12, %r14
    jmp .Lgroup_loop
    
.Lgroups_done:
    shr $1, %r12
    jmp .Lstage_loop
    
.Lstages_done:
.Ldone:
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
