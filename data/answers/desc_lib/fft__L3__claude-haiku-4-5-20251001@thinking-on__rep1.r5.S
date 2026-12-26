.globl fft

fft:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12    // r12 = n
    mov %rsi, %r13    // r13 = tw
    mov %rdx, %r14    // r14 = x
    mov %rcx, %r15    // r15 = y
    
    // Special case for n=1: just copy x[0] to y[0]
    cmp $1, %r12
    jne .L_not_n1
    movsd (%r14), %xmm0
    movsd 8(%r14), %xmm1
    movsd %xmm0, (%r15)
    movsd %xmm1, 8(%r15)
    jmp .L_done
    
.L_not_n1:
    // Load -1.0 into xmm7 for negation
    movabs $0xBFF0000000000000, %rax
    movq %rax, %xmm7
    
    xor %r8, %r8      // r8 = k (output index)
    
.L_outer:
    cmp %r12, %r8
    jge .L_done
    
    xorpd %xmm10, %xmm10   // real accumulator = 0
    xorpd %xmm11, %xmm11   // imag accumulator = 0
    
    xor %r9, %r9      // r9 = j (input index)
    
.L_inner:
    cmp %r12, %r9
    jge .L_inner_done
    
    // Load x[j]
    mov %r9, %rax
    shl $1, %rax
    movsd (%r14, %rax, 8), %xmm0  // xmm0 = x[j].real
    movsd 8(%r14, %rax, 8), %xmm1 // xmm1 = x[j].imag
    
    // Compute twiddle index: (j * k) mod n
    mov %r9, %rax
    imul %r8, %rax    // rax = j * k
    
    // Reduce modulo n
    mov %r12, %rcx
    xor %rdx, %rdx
    div %rcx          // rax = quotient, rdx = (j*k) mod n
    mov %rdx, %rax    // rax = (j*k) mod n
    
    // Get twiddle factors: use periodicity and symmetry
    // W_n^m = tw[m] for m < n/2
    // W_n^(n/2 + m) = -W_n^m
    
    mov %r12, %rcx
    shr $1, %rcx      // rcx = n/2
    
    xor %rbx, %rbx    // rbx = 0 for positive, 1 for negative
    cmp %rcx, %rax
    jl .L_index_ok
    
    // If index >= n/2, use negative of tw[index - n/2]
    sub %rcx, %rax
    mov $1, %rbx
    
.L_index_ok:
    // Load tw[rax]
    shl $1, %rax      // Multiply by 2 for complex pairs
    movsd (%r13, %rax, 8), %xmm2   // tw.real
    movsd 8(%r13, %rax, 8), %xmm3  // tw.imag
    
    // Apply sign if needed
    test %rbx, %rbx
    jz .L_no_negate
    mulsd %xmm7, %xmm2   // xmm2 *= -1.0
    mulsd %xmm7, %xmm3   // xmm3 *= -1.0
    
.L_no_negate:
    // Complex multiply: x[j] * twiddle
    // (a + bi) * (c + di) = (ac - bd) + (ad + bc)i
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4  // a*c
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5  // b*d
    subsd %xmm5, %xmm4  // ac - bd
    
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5  // a*d
    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6  // b*c
    addsd %xmm6, %xmm5  // ad + bc
    
    // Accumulate
    addsd %xmm4, %xmm10
    addsd %xmm5, %xmm11
    
    add $1, %r9
    jmp .L_inner
    
.L_inner_done:
    // Store y[k]
    mov %r8, %rax
    shl $1, %rax
    movsd %xmm10, (%r15, %rax, 8)
    movsd %xmm11, 8(%r15, %rax, 8)
    
    add $1, %r8
    jmp .L_outer
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
