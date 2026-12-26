.section .text
.globl spark_flattening

spark_flattening:
    push rbx
    push r12
    sub rsp, 24
    
    xor r8, r8
    
.loop_i:
    cmp r8, rdi
    jge .end_loop
    
    # Compute f_{i-1}
    lea r9, [r8 - 1]
    call compute_f
    movsd xmm0, xmm10
    
    # Compute f_i
    mov r9, r8
    call compute_f
    minsd xmm0, xmm10
    
    # Compute f_{i+1}
    lea r9, [r8 + 1]
    call compute_f
    minsd xmm0, xmm10
    
    # Store result
    movsd [rdx + r8*8], xmm0
    
    inc r8
    jmp .loop_i
    
.end_loop:
    add rsp, 24
    pop r12
    pop rbx
    ret

compute_f:
    mov r10, r9
    add r10, 3
    
    mov rax, r10
    imul rax, 56
    
    # Load pressures (field 4 at offset 32)
    movsd xmm0, [rsi + rax + 32]       # p_j
    movsd xmm1, [rsi + rax - 56 + 32]  # p_{j-1}
    movsd xmm2, [rsi + rax + 56 + 32]  # p_{j+1}
    movsd xmm3, [rsi + rax - 112 + 32] # p_{j-2}
    movsd xmm4, [rsi + rax + 112 + 32] # p_{j+2}
    
    # Load velocities (field 1 at offset 8)
    movsd xmm5, [rsi + rax - 56 + 8]   # u_{j-1}
    movsd xmm6, [rsi + rax + 56 + 8]   # u_{j+1}
    
    # Load gamma (field 5 at offset 40)
    movsd xmm7, [rsi + rax + 40]       # gamma_j
    
    # Compute Delta_p = |p_{j+1} - p_{j-1}|
    movsd xmm8, xmm2
    subsd xmm8, xmm1
    andpd xmm8, [rip + abs_mask]
    
    # Compute |p_{j+2} - p_{j-2}|
    movsd xmm9, xmm4
    subsd xmm9, xmm3
    andpd xmm9, [rip + abs_mask]
    
    # max(eta, |p_{j+2} - p_{j-2}|)
    maxsd xmm9, [rip + eta_const]
    
    # b_j = Delta_p / max(eta, |p_{j+2} - p_{j-2}|)
    movsd xmm10, xmm8
    divsd xmm10, xmm9
    movsd [rsp], xmm10
    
    # Z_j = Delta_p / (gamma_j * p_j)
    movsd xmm11, xmm7
    mulsd xmm11, xmm0
    movsd xmm12, xmm8
    divsd xmm12, xmm11
    movsd [rsp + 8], xmm12
    
    # a_j = max(0, min(1, (0.85 - b_j) / 0.1))
    movsd xmm13, [rip + const_085]
    subsd xmm13, xmm10
    divsd xmm13, [rip + const_01]
    minsd xmm13, [rip + const_1]
    maxsd xmm13, [rip + const_0]
    
    # Check if u_{j+1} < u_{j-1}
    comisd xmm6, xmm5
    jnb .f_is_1
    
    # u_{j+1} < u_{j-1}: f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5))
    movsd xmm14, [rip + const_075]
    subsd xmm14, xmm12
    divsd xmm14, [rip + const_05]
    minsd xmm14, [rip + const_1]
    maxsd xmm13, xmm14
    movsd xmm10, xmm13
    ret
    
.f_is_1:
    movsd xmm10, [rip + const_1]
    ret

.section .data
.align 8
eta_const:  .double 1e-99
const_0:    .double 0.0
const_1:    .double 1.0
const_01:   .double 0.1
const_05:   .double 0.5
const_075:  .double 0.75
const_085:  .double 0.85
abs_mask:   .quad 0x7fffffffffffffff
