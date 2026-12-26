.globl ni_flattening
.text
ni_flattening:
    // rdi = n
    // rsi = q
    // rdx = flat
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    // n must be at least 1
    test %rdi, %rdi
    jle .end
    
    mov %rdi, %r12            // r12 = n
    mov %rsi, %r13            // r13 = q
    mov %rdx, %r14            // r14 = flat
    
    xor %r15, %r15            // r15 = i (loop counter)
    
.loop_i:
    cmp %r12, %r15
    jge .end
    
    // Calculate base offset: 7*i*8 bytes
    mov %r15, %rbx
    imul $56, %rbx             // rbx = 7*i*8
    
    // Load pressures
    movsd 32(%r13, %rbx), %xmm10  // xmm10 = p_i
    movsd -24(%r13, %rbx), %xmm11 // xmm11 = p_{i-1}
    movsd -80(%r13, %rbx), %xmm12 // xmm12 = p_{i-2}
    movsd 88(%r13, %rbx), %xmm13  // xmm13 = p_{i+1}
    movsd 144(%r13, %rbx), %xmm14 // xmm14 = p_{i+2}
    
    // Load velocities and gamma
    movsd 8(%r13, %rbx), %xmm9    // xmm9 = u_i
    movsd 64(%r13, %rbx), %xmm8   // xmm8 = u_{i+1}
    movsd 40(%r13, %rbx), %xmm15  // xmm15 = gamma_i
    
    // Delta p_i = |p_{i+1} - p_{i-1}|
    movsd %xmm13, %xmm0
    subsd %xmm11, %xmm0
    andpd .LC_abs_mask(%rip), %xmm0  // abs
    movsd %xmm0, %xmm11           // xmm11 = Delta p_i
    
    // |p_{i+2} - p_{i-2}|
    movsd %xmm14, %xmm0
    subsd %xmm12, %xmm0
    andpd .LC_abs_mask(%rip), %xmm0
    movsd %xmm0, %xmm12           // xmm12 = |p_{i+2} - p_{i-2}|
    
    // max(eta, |p_{i+2} - p_{i-2}|)
    movsd .LC_eta(%rip), %xmm7
    maxsd %xmm7, %xmm12           // xmm12 = max(eta, |p_{i+2} - p_{i-2}|)
    
    // b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|)
    movsd %xmm11, %xmm0
    divsd %xmm12, %xmm0           // xmm0 = b_i
    
    // Z_i = Delta p_i / (gamma_i * p_i)
    movsd %xmm15, %xmm1
    mulsd %xmm10, %xmm1            // xmm1 = gamma_i * p_i
    movsd %xmm11, %xmm2
    divsd %xmm1, %xmm2             // xmm2 = Z_i
    
    // a_i = max(0, min(1, (0.85 - b_i) / 0.10))
    movsd .LC_085(%rip), %xmm3
    subsd %xmm0, %xmm3             // xmm3 = 0.85 - b_i
    movsd .LC_010(%rip), %xmm4
    divsd %xmm4, %xmm3             // xmm3 = (0.85 - b_i) / 0.10
    minsd .LC_one(%rip), %xmm3
    maxsd .LC_zero(%rip), %xmm3    // xmm3 = a_i
    
    // (0.75 - Z_i) / 0.50
    movsd .LC_075(%rip), %xmm4
    subsd %xmm2, %xmm4             // xmm4 = 0.75 - Z_i
    movsd .LC_050(%rip), %xmm1
    divsd %xmm1, %xmm4             // xmm4 = (0.75 - Z_i) / 0.50
    minsd .LC_one(%rip), %xmm4
    maxsd %xmm3, %xmm4             // xmm4 = max(a_i, min(1, ...))
    
    // Check if u_{i+1} < u_i
    ucomisd %xmm9, %xmm8
    jae .else_branch
    
    // u_{i+1} < u_i: f_i = max(a_i, min(1, (0.75 - Z_i) / 0.50))
    movsd %xmm4, %xmm0
    jmp .store_result
    
.else_branch:
    // u_{i+1} >= u_i: f_i = 1
    movsd .LC_one(%rip), %xmm0
    
.store_result:
    // flat[i] = f_i
    mov %r15, %rax
    imul $8, %rax
    movsd %xmm0, (%r14, %rax)
    
    inc %r15
    jmp .loop_i
    
.end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.LC_eta:
    .double 1e-99
.LC_085:
    .double 0.85
.LC_075:
    .double 0.75
.LC_025:
    .double 0.25
.LC_010:
    .double 0.10
.LC_050:
    .double 0.50
.LC_one:
    .double 1.0
.LC_zero:
    .double 0.0
.LC_abs_mask:
    .quad 0x7fffffffffffffff
