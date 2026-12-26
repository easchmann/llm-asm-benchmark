.section .rodata
eta: .double 1e-99
const_0p85: .double 0.85
const_0p75: .double 0.75
const_0p1: .double 0.1
const_0p5: .double 0.5
const_1: .double 1.0
const_abs_mask: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.text
.globl spark_flattening
spark_flattening:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    
    mov r12, rdi          # n
    mov r13, rsi          # q
    mov r14, rdx          # flat
    
    xor r15, r15          # i = 0
    
.loop_i:
    cmp r15, r12
    jge .done
    
    # Compute f_{i-1}
    mov rax, r15
    sub rax, 1
    call .compute_f_j
    movsd [rsp], xmm0
    
    # Compute f_i
    mov rax, r15
    call .compute_f_j
    movsd [rsp + 8], xmm0
    
    # Compute f_{i+1}
    mov rax, r15
    add rax, 1
    call .compute_f_j
    movsd [rsp + 16], xmm0
    
    # Find minimum
    movsd xmm0, [rsp]
    movsd xmm1, [rsp + 8]
    movsd xmm2, [rsp + 16]
    minsd xmm0, xmm1
    minsd xmm0, xmm2
    
    # Store result
    movsd [r14 + r15*8], xmm0
    
    inc r15
    jmp .loop_i
    
.done:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

# Compute f_j where j is in rax
# Uses r13 (q), r12 (n) as globals
# Returns result in xmm0
.compute_f_j:
    mov rsi, rax          # rsi = j
    
    # Compute cell offset: 56*j + 168
    mov rax, rsi
    imul rax, 56
    add rax, 168          # rax = base offset for cell j
    
    # Get p_{j-1}, p_{j+1}, p_{j-2}, p_{j+2}
    movsd xmm1, [r13 + rax - 56 + 32]    # p_{j-1}
    movsd xmm2, [r13 + rax + 56 + 32]    # p_{j+1}
    
    # Delta_p = |p_{j+1} - p_{j-1}|
    subsd xmm2, xmm1
    andpd xmm2, [rel const_abs_mask]
    movsd xmm3, xmm2     # xmm3 = Delta_p
    
    movsd xmm4, [r13 + rax - 112 + 32]   # p_{j-2}
    movsd xmm5, [r13 + rax + 112 + 32]   # p_{j+2}
    
    # |p_{j+2} - p_{j-2}|
    subsd xmm5, xmm4
    andpd xmm5, [rel const_abs_mask]
    
    # max(eta, |p_{j+2} - p_{j-2}|)
    movsd xmm6, [rel eta]
    maxsd xmm5, xmm6
    
    # b_j = Delta_p / max(eta, |p_{j+2} - p_{j-2}|)
    movsd xmm0, xmm3
    divsd xmm0, xmm5
    movsd xmm4, xmm0     # xmm4 = b_j
    
    # Get gamma_j and p_j
    movsd xmm5, [r13 + rax + 40]         # gamma_j
    movsd xmm6, [r13 + rax + 32]         # p_j
    
    # Z_j = Delta_p / (gamma_j * p_j)
    mulsd xmm5, xmm6
    movsd xmm0, xmm3
    divsd xmm0, xmm5
    movsd xmm7, xmm0     # xmm7 = Z_j
    
    # a_j = max(0, min(1, (0.85 - b_j) / 0.1))
    movsd xmm0, [rel const_0p85]
    subsd xmm0, xmm4
    movsd xmm1, [rel const_0p1]
    divsd xmm0, xmm1
    movsd xmm1, [rel const_1]
    minsd xmm0, xmm1
    pxor xmm1, xmm1
    maxsd xmm0, xmm1
    movsd xmm6, xmm0     # xmm6 = a_j
    
    # Get u_{j-1} and u_{j+1}
    movsd xmm0, [r13 + rax - 56 + 8]     # u_{j-1}
    movsd xmm1, [r13 + rax + 56 + 8]     # u_{j+1}
    
    # If u_{j+1} < u_{j-1}
    comisd xmm1, xmm0
    jge .u_not_less
    
    # Compute f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5))
    movsd xmm0, [rel const_0p75]
    subsd xmm0, xmm7
    movsd xmm1, [rel const_0p5]
    divsd xmm0, xmm1
    movsd xmm1, [rel const_1]
    minsd xmm0, xmm1
    maxsd xmm0, xmm6
    ret
    
.u_not_less:
    # f_j = 1
    movsd xmm0, [rel const_1]
    ret
