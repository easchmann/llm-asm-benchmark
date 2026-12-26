.global fft
.text

fft:
    // Arguments: rdi=n, rsi=tw, rdx=x, rcx=y
    
    cmp $1, %rdi
    je .n_is_1
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      // r12 = n
    mov %rsi, %r13      // r13 = tw
    mov %rdx, %r14      // r14 = x
    mov %rcx, %r15      // r15 = y
    
    xor %r8, %r8        // r8 = k (outer loop)
    
.loop_k:
    cmp %r12, %r8
    jge .end_k
    
    xorpd %xmm0, %xmm0  // accumulator real part = 0
    xorpd %xmm1, %xmm1  // accumulator imag part = 0
    
    xor %r9, %r9        // r9 = j (inner loop)
    
.loop_j:
    cmp %r12, %r9
    jge .end_j
    
    // Compute m = (j * k) % n
    mov %r9, %rax
    imul %r8, %rax
    xor %rdx, %rdx
    div %r12
    mov %rdx, %r10      // r10 = m
    
    // Determine which twiddle factor to use
    mov %r12, %rax
    shr $1, %rax        // rax = n/2
    cmp %rax, %r10
    jl .tw_positive
    
    // m >= n/2: use -tw[m - n/2]
    sub %rax, %r10
    mov %r10, %rax
    shl $4, %rax               // rax = r10 * 16
    movsd (%r13, %rax), %xmm2    // real part
    movsd 8(%r13, %rax), %xmm3   // imag part
    
    // Negate both parts
    xorpd %xmm4, %xmm4
    subsd %xmm2, %xmm4
    movsd %xmm4, %xmm2
    xorpd %xmm4, %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm4, %xmm3
    jmp .have_twiddle
    
.tw_positive:
    // m < n/2: use tw[m]
    mov %r10, %rax
    shl $4, %rax               // rax = r10 * 16
    movsd (%r13, %rax), %xmm2    // real part
    movsd 8(%r13, %rax), %xmm3   // imag part
    
.have_twiddle:
    // Load x[j]: xr in xmm4, xi in xmm5
    mov %r9, %rax
    shl $4, %rax               // rax = j * 16
    movsd (%r14, %rax), %xmm4
    movsd 8(%r14, %rax), %xmm5
    
    // Complex multiply: (xr + i*xi) * (wr + i*wi)
    // Real: xr*wr - xi*wi
    movsd %xmm4, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm5, %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    
    // Imag: xr*wi + xi*wr
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm5, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    
    // Accumulate
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm1
    
    inc %r9
    jmp .loop_j
    
.end_j:
    // Store y[k]
    mov %r8, %rax
    shl $4, %rax               // rax = k * 16
    movsd %xmm0, (%r15, %rax)
    movsd %xmm1, 8(%r15, %rax)
    
    inc %r8
    jmp .loop_k
    
.end_k:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.n_is_1:
    movsd (%rdx), %xmm0
    movsd %xmm0, (%rcx)
    movsd 8(%rdx), %xmm0
    movsd %xmm0, 8(%rcx)
    ret
