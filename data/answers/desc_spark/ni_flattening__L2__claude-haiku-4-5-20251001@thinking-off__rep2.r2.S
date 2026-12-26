.text
.globl ni_flattening

ni_flattening:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (pointer to state array)
    # rdx = flat (pointer to output array)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    cmpq $0, %rdi
    jle .done
    
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = q
    movq %rdx, %r14        # r14 = flat
    xorq %r15, %r15        # r15 = i (loop counter)
    
    movsd .eta(%rip), %xmm15  # xmm15 = eta = 1e-99
    
.loop:
    cmpq %r12, %r15
    jge .done
    
    # Load pressures: p_{i-2}, p_{i-1}, p_i, p_{i+1}, p_{i+2}
    # Pressure is at offset 4*8 in the 7-double cell structure
    # Cell i in the q array is at offset (i+2)*7*8
    
    # p_{i-2}: cell (i-2), offset = ((i-2)+2)*7*8 = i*7*8, + 4*8 for pressure
    movq %r15, %rax
    imulq $56, %rax        # 7*8 = 56
    movsd 32(%r13,%rax), %xmm0  # p_{i-2} at offset 4*8=32
    
    # p_{i-1}: cell (i-1), offset = ((i-1)+2)*7*8 = (i+1)*7*8
    movq %r15, %rax
    addq $1, %rax
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm1  # p_{i-1}
    
    # p_i: cell i, offset = (i+2)*7*8
    movq %r15, %rax
    addq $2, %rax
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm2  # p_i
    
    # p_{i+1}: cell (i+1), offset = (i+3)*7*8
    movq %r15, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm3  # p_{i+1}
    
    # p_{i+2}: cell (i+2), offset = (i+4)*7*8
    movq %r15, %rax
    addq $4, %rax
    imulq $56, %rax
    movsd 32(%r13,%rax), %xmm4  # p_{i+2}
    
    # Load velocities: u_{i-1}, u_i, u_{i+1}
    # x-velocity is at offset 1*8 in cell structure
    
    # u_{i-1}: cell (i-1), offset = (i+1)*7*8
    movq %r15, %rax
    addq $1, %rax
    imulq $56, %rax
    movsd 8(%r13,%rax), %xmm5   # u_{i-1}
    
    # u_i: cell i, offset = (i+2)*7*8
    movq %r15, %rax
    addq $2, %rax
    imulq $56, %rax
    movsd 8(%r13,%rax), %xmm6   # u_i
    
    # u_{i+1}: cell (i+1), offset = (i+3)*7*8
    movq %r15, %rax
    addq $3, %rax
    imulq $56, %rax
    movsd 8(%r13,%rax), %xmm7   # u_{i+1}
    
    # Load gamma_i (index 5, offset 5*8 = 40)
    movq %r15, %rax
    addq $2, %rax
    imulq $56, %rax
    movsd 40(%r13,%rax), %xmm8  # gamma_i
    
    # Compute Delta p_i = |p_{i+1} - p_{i-1}|
    movsd %xmm3, %xmm9
    subsd %xmm1, %xmm9    # xmm9 = p_{i+1} - p_{i-1}
    
    # Compute absolute value using abs instruction/trick
    movsd %xmm9, %xmm11
    movsd .abs_mask(%rip), %xmm10
    andpd %xmm10, %xmm11  # xmm11 = |p_{i+1} - p_{i-1}|
    
    # Compute |p_{i+2} - p_{i-2}|
    movsd %xmm4, %xmm9
    subsd %xmm0, %xmm9    # xmm9 = p_{i+2} - p_{i-2}
    
    movsd %xmm9, %xmm10
    movsd .abs_mask(%rip), %xmm0
    andpd %xmm0, %xmm10   # xmm10 = |p_{i+2} - p_{i-2}|
    
    # Compute max(eta, |p_{i+2} - p_{i-2}|)
    maxsd %xmm15, %xmm10  # max with eta
    
    # Compute b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|)
    movsd %xmm11, %xmm9
    divsd %xmm10, %xmm9   # xmm9 = b_i
    
    # Compute Z_i = Delta p_i / (gamma_i * p_i)
    movsd %xmm8, %xmm10
    mulsd %xmm2, %xmm10   # gamma_i * p_i
    movsd %xmm11, %xmm12
    divsd %xmm10, %xmm12  # xmm12 = Z_i
    
    # Compute a_i = max(0, min(1, (0.85 - b_i) / (0.85 - 0.75)))
    movsd .const_085(%rip), %xmm10
    subsd %xmm9, %xmm10   # 0.85 - b_i
    
    movsd .const_01(%rip), %xmm13
    divsd %xmm13, %xmm10  # divide by 0.1
    
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm10  # max(0, ...)
    
    movsd .const_1(%rip), %xmm13
    minsd %xmm13, %xmm10  # min(1, ...)
    
    # xmm10 = a_i
    
    # Check if u_{i+1} < u_i
    comisd %xmm6, %xmm7   # compare u_{i+1} with u_i
    jae .set_one          # if u_{i+1} >= u_i, f_i = 1
    
    # u_{i+1} < u_i, compute f_i = max(a_i, min(1, (0.75 - Z_i) / (0.75 - 0.25)))
    movsd .const_075(%rip), %xmm13
    subsd %xmm12, %xmm13  # 0.75 - Z_i
    
    movsd .const_05(%rip), %xmm14
    divsd %xmm14, %xmm13  # divide by 0.5
    
    movsd .const_1(%rip), %xmm14
    minsd %xmm14, %xmm13  # min(1, ...)
    
    maxsd %xmm13, %xmm10  # max(a_i, ...)
    
    jmp .store_result
    
.set_one:
    movsd .const_1(%rip), %xmm10
    
.store_result:
    movsd %xmm10, (%r14,%r15,8)
    
    incq %r15
    jmp .loop
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.eta:
    .double 1e-99
.const_085:
    .double 0.85
.const_075:
    .double 0.75
.const_05:
    .double 0.5
.const_01:
    .double 0.1
.const_1:
    .double 1.0
.abs_mask:
    .quad 0x7fffffffffffffff
