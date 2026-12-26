.section .text
.globl spark_flattening

spark_flattening:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8  # Allocate space for min_val
    
    mov r12, rdi  # n
    mov r13, rsi  # q pointer
    mov r14, rdx  # flat pointer
    
    xor r15, r15  # i = 0
    
.L_cell_loop:
    cmp r15, r12
    jge .L_end
    
    # Initialize min_val to 1.0
    movsd xmm0, [rel .L_one]
    movsd [rsp], xmm0
    
    # j = i - 1
    lea rbx, [r15 - 1]
    
.L_j_loop:
    cmp rbx, r15
    jg .L_j_done
    
    # Load v[j+1] and v[j-1]
    lea rax, [rbx + 4]
    imul rax, 56
    movsd xmm1, [r13 + rax + 8]
    
    lea rax, [rbx + 2]
    imul rax, 56
    movsd xmm2, [r13 + rax + 8]
    
    ucomisd xmm1, xmm2
    jae .L_velocity_not_less
    
    # v[j+1] < v[j-1]: compute formula
    
    # Load p[j+1] and p[j-1]
    lea rax, [rbx + 4]
    imul rax, 56
    movsd xmm1, [r13 + rax + 32]
    
    lea rax, [rbx + 2]
    imul rax, 56
    movsd xmm2, [r13 + rax + 32]
    
    # d = |p[j+1] - p[j-1]|
    subsd xmm1, xmm2
    andpd xmm1, [rel .L_abs_mask]
    
    # Load p[j+2] and p[j-2]
    lea rax, [rbx + 5]
    imul rax, 56
    movsd xmm2, [r13 + rax + 32]
    
    lea rax, [rbx + 1]
    imul rax, 56
    movsd xmm3, [r13 + rax + 32]
    
    subsd xmm2, xmm3
    andpd xmm2, [rel .L_abs_mask]
    
    # beta_denom = max(|p[j+2] - p[j-2]|, 1e-99)
    maxsd xmm2, [rel .L_min_beta_denom]
    
    # beta = d / beta_denom
    movsd xmm3, xmm1
    divsd xmm3, xmm2
    
    # Load p[j] and gamma[j]
    lea rax, [rbx + 3]
    imul rax, 56
    movsd xmm4, [r13 + rax + 32]
    movsd xmm5, [r13 + rax + 40]
    
    # z = d / (gamma[j] * p[j])
    mulsd xmm5, xmm4
    movsd xmm4, xmm1
    divsd xmm4, xmm5
    
    # A = (0.85 - beta) / 0.1
    movsd xmm5, [rel .L_085]
    subsd xmm5, xmm3
    divsd xmm5, [rel .L_01]
    
    # Clamp A to [0, 1]
    xorpd xmm6, xmm6
    maxsd xmm5, xmm6
    movsd xmm6, [rel .L_one]
    minsd xmm5, xmm6
    
    # B = (0.75 - z) / 0.5
    movsd xmm6, [rel .L_075]
    subsd xmm6, xmm4
    divsd xmm6, [rel .L_05]
    
    # Clamp B to [0, 1]
    xorpd xmm7, xmm7
    maxsd xmm6, xmm7
    movsd xmm7, [rel .L_one]
    minsd xmm6, xmm7
    
    # value_j = max(A, B)
    maxsd xmm5, xmm6
    
    jmp .L_update_min
    
.L_velocity_not_less:
    movsd xmm5, [rel .L_one]
    
.L_update_min:
    movsd xmm7, [rsp]
    minsd xmm7, xmm5
    movsd [rsp], xmm7
    
    inc rbx
    jmp .L_j_loop
    
.L_j_done:
    movsd xmm7, [rsp]
    movsd [r14 + r15*8], xmm7
    
    inc r15
    jmp .L_cell_loop
    
.L_end:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 16
.L_one:
    .double 1.0
.L_085:
    .double 0.85
.L_075:
    .double 0.75
.L_01:
    .double 0.1
.L_05:
    .double 0.5
.L_abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.L_min_beta_denom:
    .double 1e-99
