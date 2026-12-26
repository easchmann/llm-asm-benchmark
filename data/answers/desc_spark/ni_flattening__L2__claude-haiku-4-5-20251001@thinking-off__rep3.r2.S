.globl ni_flattening
.text
ni_flattening:
    // rdi = n
    // rsi = q
    // rdx = flat
    
    push %rbp
    mov %rsp, %rbp
    sub $8, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    test %rdi, %rdi
    jle .end
    
    mov %rdi, %r12            // r12 = n
    mov %rsi, %r13            // r13 = q
    mov %rdx, %r14            // r14 = flat
    
    xor %r15, %r15            // r15 = i (loop counter)
    
.loop_i:
    cmp %r12, %r15
    jge .end
    
    // Calculate offsets: cell i is at index (i+2)
    // q[7*(i+2)+v] means base offset is 7*(i+2)*8
    mov %r15, %rax
    add $2, %rax              // rax = i+2
    imul $56, %rax            // rax = 7*(i+2)*8 = base offset for cell i
    
    // Load all needed values
    // Pressure is at index 4: 4*8 = 32 bytes from cell base
    movsd 32(%r13, %rax), %xmm10   // xmm10 = p_i
    
    // p_{i-1} is at cell (i+1): 7*(i+1)*8 + 32
    mov %r15, %rbx
    add $1, %rbx
    imul $56, %rbx
    movsd 32(%r13, %rbx), %xmm11   // xmm11 = p_{i-1}
    
    // p_{i+1} is at cell (i+3): 7*(i+3)*8 + 32
    mov %r15, %rcx
    add $3, %rcx
    imul $56, %rcx
    movsd 32(%r13, %rcx), %xmm13   // xmm13 = p_{i+1}
    
    // p_{i-2} is at cell i: 7*i*8 + 32
    mov %r15, %rbx
    imul $56, %rbx
    movsd 32(%r13, %rbx), %xmm12   // xmm12 = p_{i-2}
    
    // p_{i+2} is at cell (i+4): 7*(i+4)*8 + 32
    mov %r15, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd 32(%r13, %rcx), %xmm14   // xmm14 = p_{i+2}
    
    // u_i is at index 1: 1*8 = 8 bytes from cell i base
    mov %r15, %rax
    add $2, %rax
    imul $56, %rax
    movsd 8(%r13, %rax), %xmm9     // xmm9 = u_i
    
    // u_{i+1} is at cell (i+3), index 1
    mov %r15, %rcx
    add $3, %rcx
    imul $56, %rcx
    movsd 8(%r13, %rcx), %xmm8     // xmm8 = u_{i+1}
    
    // gamma_i is at index 5: 5*8 = 40 bytes from cell i base
    mov %r15, %rax
    add $2, %rax
    imul $56, %rax
    movsd 40(%r13, %rax), %xmm15   // xmm15 = gamma_i
    
    // Delta p_i = |p_{i+1} - p_{i-1}|
    movsd %xmm13, %xmm0
    subsd %xmm11, %xmm0
    andpd .LC_abs_mask(%rip), %xmm0
    movsd %xmm0, %xmm11           // xmm11 = Delta p_i
    
    // |p_{i+2} - p_{i-2}|
    movsd %xmm14, %xmm0
    subsd %xmm12, %xmm0
    andpd .LC_abs_mask(%rip), %xmm0
    movsd %xmm0, %xmm12           // xmm12 = |p_{i+2} - p_{i-2}|
    
    // max(eta, |p_{i+2} - p_{i-2}|)
    movsd .LC_eta(%rip), %xmm7
    maxsd %xmm7, %xmm12
    
    // b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|)
    movsd %xmm11, %xmm0
    divsd %xmm12, %xmm0
    
    // Z_i = Delta p_i / (gamma_i * p_i)
    movsd %xmm15, %xmm1
    mulsd %xmm10, %xmm1
    movsd %xmm11, %xmm2
    divsd %xmm1, %xmm2
    
    // a_i = max(0, min(1, (0.85 - b_i) / 0.10))
    movsd .LC_085(%rip), %xmm3
    subsd %xmm0, %xmm3
    movsd .LC_010(%rip), %xmm4
    divsd %xmm4, %xmm3
    minsd .LC_one(%rip), %xmm3
    maxsd .LC_zero(%rip), %xmm3
    
    // (0.75 - Z_i) / 0.50
    movsd .LC_075(%rip), %xmm4
    subsd %xmm2, %xmm4
    movsd .LC_050(%rip), %xmm1
    divsd %xmm1, %xmm4
    minsd .LC_one(%rip), %xmm4
    maxsd %xmm3, %xmm4
    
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
    add $8, %rsp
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
