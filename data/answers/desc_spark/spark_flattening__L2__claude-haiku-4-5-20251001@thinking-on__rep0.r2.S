.section .text
.globl spark_flattening

spark_flattening:
    pushq %rbx
    pushq %r12
    subq $16, %rsp
    
    xorq %r8, %r8
    
.loop_i:
    cmpq %rdi, %r8
    jge .end_loop
    
    # Compute f_{i-1}, f_i, f_{i+1} and take minimum
    
    # j = i - 1
    movq %r8, %rcx
    subq $1, %rcx
    call .compute_f
    movsd %xmm0, %xmm10   # min_f = f_{i-1}
    
    # j = i
    movq %r8, %rcx
    call .compute_f
    minsd %xmm0, %xmm10
    
    # j = i + 1
    movq %r8, %rcx
    addq $1, %rcx
    call .compute_f
    minsd %xmm0, %xmm10
    
    # Store result
    movsd %xmm10, (%rdx, %r8, 8)
    
    incq %r8
    jmp .loop_i
    
.end_loop:
    addq $16, %rsp
    popq %r12
    popq %rbx
    ret

.compute_f:
    # rcx = j, rsi = q, rdi = n, rdx = flat
    subq $16, %rsp
    
    # Compute cell offset: (j+3)*56
    leaq 3(%rcx), %rax
    imulq $56, %rax
    
    # Load values
    movsd 32(%rsi, %rax), %xmm0        # p_j (field 4)
    movsd -24(%rsi, %rax), %xmm1       # p_{j-1}
    movsd 88(%rsi, %rax), %xmm2        # p_{j+1}
    movsd -80(%rsi, %rax), %xmm3       # p_{j-2}
    movsd 144(%rsi, %rax), %xmm4       # p_{j+2}
    movsd -48(%rsi, %rax), %xmm5       # u_{j-1} (field 1)
    movsd 64(%rsi, %rax), %xmm6        # u_{j+1}
    movsd 40(%rsi, %rax), %xmm7        # gamma_j (field 5)
    
    # Compute Delta_p = |p_{j+1} - p_{j-1}|
    movsd %xmm2, %xmm8
    subsd %xmm1, %xmm8
    andpd .abs_mask(%rip), %xmm8
    movsd %xmm8, (%rsp)
    
    # Compute |p_{j+2} - p_{j-2}|
    movsd %xmm4, %xmm9
    subsd %xmm3, %xmm9
    andpd .abs_mask(%rip), %xmm9
    
    # max(eta, |p_{j+2} - p_{j-2}|)
    movsd .eta_const(%rip), %xmm10
    comisd %xmm9, %xmm10
    jbe .use_pmax
    movsd %xmm9, %xmm10
.use_pmax:
    
    # b_j = Delta_p / max(eta, |p_{j+2} - p_{j-2}|)
    movsd (%rsp), %xmm8
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11
    movsd %xmm11, (%rsp)
    
    # Z_j = Delta_p / (gamma_j * p_j)
    movsd %xmm7, %xmm12
    mulsd %xmm0, %xmm12
    movsd %xmm8, %xmm13
    divsd %xmm12, %xmm13
    movsd %xmm13, 8(%rsp)
    
    # a_j = max(0, min(1, (0.85 - b_j) / 0.1))
    movsd .const_085(%rip), %xmm12
    subsd %xmm11, %xmm12
    movsd .const_01(%rip), %xmm14
    divsd %xmm14, %xmm12
    movsd .const_1(%rip), %xmm14
    comisd %xmm14, %xmm12
    jbe .a_le_1
    movsd %xmm14, %xmm12
.a_le_1:
    movsd .const_0(%rip), %xmm14
    comisd %xmm12, %xmm14
    jbe .a_ge_0
    movsd %xmm14, %xmm12
.a_ge_0:
    
    # Check if u_{j+1} < u_{j-1}
    comisd %xmm5, %xmm6
    jae .f_is_1
    
    # u_{j+1} < u_{j-1}: f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5))
    movsd 8(%rsp), %xmm13
    movsd .const_075(%rip), %xmm14
    subsd %xmm13, %xmm14
    movsd .const_05(%rip), %xmm15
    divsd %xmm15, %xmm14
    movsd .const_1(%rip), %xmm15
    comisd %xmm15, %xmm14
    jbe .f_le_1
    movsd %xmm15, %xmm14
.f_le_1:
    comisd %xmm14, %xmm12
    jae .result_a
    movsd %xmm14, %xmm12
.result_a:
    movsd %xmm12, %xmm0
    addq $16, %rsp
    ret
    
.f_is_1:
    movsd .const_1(%rip), %xmm0
    addq $16, %rsp
    ret

.section .data
.align 16
.eta_const:    .double 1e-99
.const_0:      .double 0.0
.const_1:      .double 1.0
.const_01:     .double 0.1
.const_05:     .double 0.5
.const_075:    .double 0.75
.const_085:    .double 0.85
.abs_mask:     .quad 0x7fffffffffffffff, 0x7fffffffffffffff
