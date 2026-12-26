.section .text
.globl spark_flattening

spark_flattening:
    pushq %rbx
    pushq %r12
    subq $24, %rsp
    
    xorq %r8, %r8
    
.loop_i:
    cmpq %rdi, %r8
    jge .end_loop
    
    # Compute f_{i-1}
    leaq -1(%r8), %r9
    call compute_f
    movsd %xmm0, %xmm10
    
    # Compute f_i
    movq %r8, %r9
    call compute_f
    minsd %xmm10, %xmm0
    movsd %xmm0, %xmm10
    
    # Compute f_{i+1}
    leaq 1(%r8), %r9
    call compute_f
    minsd %xmm10, %xmm0
    
    # Store result
    movsd %xmm0, (%rdx, %r8, 8)
    
    incq %r8
    jmp .loop_i
    
.end_loop:
    addq $24, %rsp
    popq %r12
    popq %rbx
    ret

compute_f:
    movq %r9, %r10
    addq $3, %r10
    
    movq %r10, %rax
    imulq $56, %rax
    
    # Load pressures (field 4 at offset 32 bytes)
    movsd 32(%rsi, %rax, 1), %xmm0        # p_j
    movsd -24(%rsi, %rax, 1), %xmm1       # p_{j-1}
    movsd 88(%rsi, %rax, 1), %xmm2        # p_{j+1}
    movsd -80(%rsi, %rax, 1), %xmm3       # p_{j-2}
    movsd 144(%rsi, %rax, 1), %xmm4       # p_{j+2}
    
    # Load velocities (field 1 at offset 8)
    movsd -48(%rsi, %rax, 1), %xmm5       # u_{j-1}
    movsd 64(%rsi, %rax, 1), %xmm6        # u_{j+1}
    
    # Load gamma (field 5 at offset 40)
    movsd 40(%rsi, %rax, 1), %xmm7        # gamma_j
    
    # Compute Delta_p = |p_{j+1} - p_{j-1}|
    movsd %xmm2, %xmm8
    subsd %xmm1, %xmm8
    andpd abs_mask(%rip), %xmm8
    
    # Compute |p_{j+2} - p_{j-2}|
    movsd %xmm4, %xmm9
    subsd %xmm3, %xmm9
    andpd abs_mask(%rip), %xmm9
    
    # max(eta, |p_{j+2} - p_{j-2}|)
    maxsd eta_const(%rip), %xmm9
    
    # b_j = Delta_p / max(eta, |p_{j+2} - p_{j-2}|)
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    movsd %xmm10, (%rsp)
    
    # Z_j = Delta_p / (gamma_j * p_j)
    movsd %xmm7, %xmm11
    mulsd %xmm0, %xmm11
    movsd %xmm8, %xmm12
    divsd %xmm11, %xmm12
    movsd %xmm12, 8(%rsp)
    
    # a_j = max(0, min(1, (0.85 - b_j) / 0.1))
    movsd const_085(%rip), %xmm13
    subsd %xmm10, %xmm13
    divsd const_01(%rip), %xmm13
    minsd const_1(%rip), %xmm13
    maxsd const_0(%rip), %xmm13
    
    # Check if u_{j+1} < u_{j-1}
    comisd %xmm5, %xmm6
    jnb .f_is_1
    
    # u_{j+1} < u_{j-1}: f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5))
    movsd const_075(%rip), %xmm14
    subsd %xmm12, %xmm14
    divsd const_05(%rip), %xmm14
    minsd const_1(%rip), %xmm14
    maxsd %xmm14, %xmm13
    movsd %xmm13, %xmm0
    ret
    
.f_is_1:
    movsd const_1(%rip), %xmm0
    ret

.section .data
.align 16
eta_const:  .double 1e-99
const_0:    .double 0.0
const_1:    .double 1.0
const_01:   .double 0.1
const_05:   .double 0.5
const_075:  .double 0.75
const_085:  .double 0.85
abs_mask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
