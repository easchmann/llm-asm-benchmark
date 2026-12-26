.section .rodata
.align 8
const_0p85: .double 0.85
const_0p75: .double 0.75
const_0p25: .double 0.25
const_0p1:  .double 0.1
const_0p5:  .double 0.5
const_1e_minus_99: .double 1e-99
const_1p0: .double 1.0
const_0p0: .double 0.0
const_sign_mask: .quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_flattening
spark_flattening:
    push rbp
    mov rbp, rsp
    sub rsp, 32
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = q
    mov r14, rdx        # r14 = flat
    xor r15, r15        # r15 = i (loop counter)
    
.loop_i:
    cmp r15, r12
    jge .end_loop_i
    
    # Compute value for j = i-1
    mov rax, r15
    sub rax, 1
    call .compute_value
    movsd [rsp], xmm0
    
    # Compute value for j = i
    mov rax, r15
    call .compute_value
    movsd [rsp + 8], xmm0
    
    # Compute value for j = i+1
    mov rax, r15
    add rax, 1
    call .compute_value
    movsd [rsp + 16], xmm0
    
    # flat[i] = min of three values
    movsd xmm0, [rsp]
    movsd xmm1, [rsp + 8]
    movsd xmm2, [rsp + 16]
    minsd xmm0, xmm1
    minsd xmm0, xmm2
    
    movsd [r14 + r15*8], xmm0
    
    inc r15
    jmp .loop_i
    
.end_loop_i:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    mov rsp, rbp
    pop rbp
    ret

# Helper: compute flattening value for cell j
# Arguments: rax = j, r13 = q
# Returns: xmm0 = value in [0, 1]
.compute_value:
    mov rbx, rax
    imul rbx, 56        # rbx = base offset 56*j
    
    # Load pressures
    movsd xmm0, [r13 + rbx + 88]    # p[j-2]
    movsd xmm1, [r13 + rbx + 144]   # p[j-1]
    movsd xmm2, [r13 + rbx + 200]   # p[j]
    movsd xmm3, [r13 + rbx + 256]   # p[j+1]
    movsd xmm4, [r13 + rbx + 312]   # p[j+2]
    
    # d = |p[j+1] - p[j-1]|
    movsd xmm5, xmm3
    subsd xmm5, xmm1
    andpd xmm5, [rel const_sign_mask]
    
    # delta = |p[j+2] - p[j-2]|
    movsd xmm6, xmm4
    subsd xmm6, xmm0
    andpd xmm6, [rel const_sign_mask]
    
    # delta = max(delta, 1e-99)
    maxsd xmm6, [rel const_1e_minus_99]
    
    # beta = d / delta
    movsd xmm7, xmm5
    divsd xmm7, xmm6
    
    # z = d / (gamma[j] * p[j])
    movsd xmm8, [r13 + rbx + 208]   # gamma[j]
    mulsd xmm8, xmm2                # gamma[j] * p[j]
    movsd xmm9, xmm5
    divsd xmm9, xmm8
    
    # Load velocities
    movsd xmm10, [r13 + rbx + 120]  # v[j-1]
    movsd xmm11, [r13 + rbx + 232]  # v[j+1]
    
    # Check if v[j+1] < v[j-1]
    comisd xmm11, xmm10
    jae .value_is_1
    
    # v[j+1] < v[j-1]: compute max of two terms
    # term1 = clamp((0.85 - beta) / 0.1, 0, 1)
    movsd xmm0, [rel const_0p85]
    subsd xmm0, xmm7
    divsd xmm0, [rel const_0p1]
    maxsd xmm0, [rel const_0p0]
    minsd xmm0, [rel const_1p0]
    
    # term2 = min((0.75 - z) / 0.5, 1)
    movsd xmm1, [rel const_0p75]
    subsd xmm1, xmm9
    divsd xmm1, [rel const_0p5]
    minsd xmm1, [rel const_1p0]
    
    # value = max(term1, term2)
    maxsd xmm0, xmm1
    ret
    
.value_is_1:
    movsd xmm0, [rel const_1p0]
    ret
