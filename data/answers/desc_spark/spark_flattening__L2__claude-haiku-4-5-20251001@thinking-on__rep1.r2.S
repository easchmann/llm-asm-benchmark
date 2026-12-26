.section .rodata
.align 16
sign_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 8
eta_const:
    .double 1e-99

.section .text
.globl spark_flattening
.type spark_flattening, @function

spark_flattening:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    mov %rdi, %r12        # n
    mov %rsi, %r13        # q
    mov %rdx, %r14        # flat
    xor %r15, %r15        # i = 0
    
.Lmain_loop:
    cmp %r12, %r15
    jge .Ldone
    
    # Compute f_{i-1}, f_i, f_{i+1}
    mov %r15, %rax
    sub $1, %rax
    call .Lcompute_f
    movsd %xmm0, -8(%rsp)
    
    mov %r15, %rax
    call .Lcompute_f
    movsd %xmm0, -16(%rsp)
    
    mov %r15, %rax
    add $1, %rax
    call .Lcompute_f
    
    # flat[i] = min(f_{i-1}, f_i, f_{i+1})
    movsd -8(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd -16(%rsp), %xmm1
    minsd %xmm1, %xmm0
    
    movsd %xmm0, (%r14, %r15, 8)
    
    inc %r15
    jmp .Lmain_loop
    
.Ldone:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# compute_f(j in %rax) -> result in %xmm0
.Lcompute_f:
    push %rbx
    push %r12
    
    mov %rax, %rbx        # j
    
    # Calculate base offset for cell j: 56*j + 200 (pressure at offset 25*8)
    mov %rbx, %rcx
    imul $56, %rcx
    add $200, %rcx
    
    # Load pressures: p_j, p_{j-1}, p_{j+1}, p_{j-2}, p_{j+2}
    movsd (%r13, %rcx), %xmm0      # p_j
    movsd -56(%r13, %rcx), %xmm1   # p_{j-1}
    movsd 56(%r13, %rcx), %xmm2    # p_{j+1}
    movsd -112(%r13, %rcx), %xmm3  # p_{j-2}
    movsd 112(%r13, %rcx), %xmm4   # p_{j+2}
    
    # Delta p_j = |p_{j+1} - p_{j-1}|
    subsd %xmm1, %xmm2
    andpd sign_mask(%rip), %xmm2
    movsd %xmm2, %xmm5            # Delta p_j
    
    # |p_{j+2} - p_{j-2}|
    subsd %xmm3, %xmm4
    andpd sign_mask(%rip), %xmm4
    
    # b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    movsd eta_const(%rip), %xmm3
    maxsd %xmm4, %xmm3
    movsd %xmm5, %xmm6
    divsd %xmm3, %xmm6            # b_j
    
    # Z_j = Delta p_j / (gamma_j * p_j)
    mov %rbx, %rcx
    imul $56, %rcx
    add $208, %rcx                 # gamma offset
    movsd (%r13, %rcx), %xmm3      # gamma_j
    mulsd %xmm0, %xmm3            # gamma_j * p_j
    movsd %xmm5, %xmm7
    divsd %xmm3, %xmm7            # Z_j
    
    # a_j = max(0, min(1, (0.85 - b_j) / 0.1))
    movsd %xmm6, %xmm3            # b_j
    mov $0x3fb999999999999a, %rcx  # 0.85
    mov %rcx, -8(%rsp)
    movsd -8(%rsp), %xmm4
    subsd %xmm3, %xmm4            # 0.85 - b_j
    mov $0x3fb999999999999a, %rcx
    sub $0x3f9999999999999a, %rcx  # 0.1
    mov %rcx, -8(%rsp)
    movsd -8(%rsp), %xmm3
    divsd %xmm3, %xmm4
    mov $0x3ff0000000000000, %rcx  # 1.0
    mov %rcx, -8(%rsp)
    movsd -8(%rsp), %xmm3
    minsd %xmm4, %xmm3
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm3            # a_j
    
    # Load u_{j-1} and u_{j+1} (x-velocity at offset 22*8 = 176)
    mov %rbx, %rcx
    imul $56, %rcx
    add $176, %rcx
    movsd -56(%r13, %rcx), %xmm0   # u_{j-1}
    movsd 56(%r13, %rcx), %xmm1    # u_{j+1}
    
    # Check if u_{j+1} < u_{j-1}
    comisd %xmm0, %xmm1
    jae .Lf_else
    
    # f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5))
    mov $0x3fe8000000000000, %rcx  # 0.75
    mov %rcx, -8(%rsp)
    movsd -8(%rsp), %xmm4
    subsd %xmm7, %xmm4            # 0.75 - Z_j
    mov $0x3fe0000000000000, %rcx  # 0.5
    mov %rcx, -8(%rsp)
    movsd -8(%rsp), %xmm2
    divsd %xmm2, %xmm4
    mov $0x3ff0000000000000, %rcx  # 1.0
    mov %rcx, -8(%rsp)
    movsd -8(%rsp), %xmm2
    minsd %xmm4, %xmm2
    maxsd %xmm3, %xmm2            # max(a_j, ...)
    movsd %xmm2, %xmm0
    jmp .Lf_done
    
.Lf_else:
    mov $0x3ff0000000000000, %rcx  # 1.0
    mov %rcx, -8(%rsp)
    movsd -8(%rsp), %xmm0
    
.Lf_done:
    pop %r12
    pop %rbx
    ret
