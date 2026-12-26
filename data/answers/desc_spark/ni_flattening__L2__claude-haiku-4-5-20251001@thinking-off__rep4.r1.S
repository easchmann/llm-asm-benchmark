.globl ni_flattening
.section .rodata
.align 8
eta_val: .double 1e-99
c085: .double 0.85
c075: .double 0.75
c025: .double 0.25
c01: .double 0.10
c05: .double 0.50
c1: .double 1.0
sign_mask: .quad 0x7fffffffffffffff

ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    
    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = q
    xor %rbx, %rbx            # rbx = i (loop counter)
    
.loop:
    cmp %rbx, %r12
    jle .done
    
    # Offsets into q: cell j at guard index (j+2), so q[7*(j+2)+offset]
    # For cell i: guard_index = i+2
    # For cell i-2: guard_index = i, offset_base = 7*i
    # For cell i-1: guard_index = i+1, offset_base = 7*(i+1)
    # For cell i: guard_index = i+2, offset_base = 7*(i+2)
    # For cell i+1: guard_index = i+3, offset_base = 7*(i+3)
    # For cell i+2: guard_index = i+4, offset_base = 7*(i+4)
    
    mov %rbx, %rax
    add $2, %rax
    imul $56, %rax            # 7*8 bytes for cell i at guard index i+2
    mov %rbx, %rcx
    imul $56, %rcx            # 7*8 bytes for cell i-2 at guard index i
    
    # Load p[i-2], p[i-1], p[i], p[i+1], p[i+2] (pressure at offset 4*8 = 32)
    movsd 32(%r13,%rcx), %xmm0   # p[i-2]
    movsd 32+56(%r13,%rcx), %xmm1  # p[i-1]
    movsd 32(%r13,%rax), %xmm2   # p[i]
    movsd 32+56(%r13,%rax), %xmm3  # p[i+1]
    movsd 32+112(%r13,%rcx), %xmm4 # p[i+2]
    
    # Load u[i] and u[i+1] (velocity at offset 1*8 = 8)
    movsd 8(%r13,%rax), %xmm5   # u[i]
    movsd 8+56(%r13,%rax), %xmm6  # u[i+1]
    
    # Load gamma[i] (gamma at offset 5*8 = 40)
    movsd 40(%r13,%rax), %xmm7  # gamma[i]
    
    # Delta p_i = |p[i+1] - p[i-1]|
    subsd %xmm1, %xmm3
    andpd sign_mask(%rip), %xmm3
    movsd %xmm3, %xmm8         # xmm8 = Delta p_i
    
    # |p[i+2] - p[i-2]|
    subsd %xmm0, %xmm4
    andpd sign_mask(%rip), %xmm4  # xmm4 = |p[i+2] - p[i-2]|
    
    # b_i = Delta p_i / max(eta, |p[i+2] - p[i-2]|)
    movsd eta_val(%rip), %xmm9
    maxsd %xmm4, %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10        # xmm10 = b_i
    
    # Z_i = Delta p_i / (gamma_i * p[i])
    movsd %xmm7, %xmm11
    mulsd %xmm2, %xmm11
    movsd %xmm8, %xmm12
    divsd %xmm11, %xmm12       # xmm12 = Z_i
    
    # a_i = max(0, min(1, (0.85 - b_i) / 0.10))
    movsd c085(%rip), %xmm11
    subsd %xmm10, %xmm11
    divsd c01(%rip), %xmm11
    minsd c1(%rip), %xmm11
    xorpd %xmm9, %xmm9
    maxsd %xmm9, %xmm11        # xmm11 = a_i
    
    # temp = min(1, (0.75 - Z_i) / 0.50)
    movsd c075(%rip), %xmm13
    subsd %xmm12, %xmm13
    divsd c05(%rip), %xmm13
    minsd c1(%rip), %xmm13     # xmm13 = min(1, (0.75 - Z_i) / 0.50)
    
    # Check if u[i+1] < u[i]
    ucomisd %xmm5, %xmm6
    jae .flatten_one
    
    # f_i = max(a_i, temp)
    maxsd %xmm11, %xmm13
    jmp .store
    
.flatten_one:
    movsd c1(%rip), %xmm13
    
.store:
    movsd %xmm13, (%rdx,%rbx,8)
    
    inc %rbx
    jmp .loop
    
.done:
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
