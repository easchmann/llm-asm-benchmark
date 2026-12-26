.globl spark_flattening

.section .rodata
.align 8
eta_value:
    .double 1e-99
point_85:
    .double 0.85
point_75:
    .double 0.75
point_25:
    .double 0.25
one:
    .double 1.0
zero:
    .double 0.0
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF

spark_flattening:
    # rdi = n
    # rsi = q (pointer to primitive state array)
    # rdx = flat (output array)
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8
    
    mov r12, rdi            # r12 = n
    mov r13, rsi            # r13 = q pointer
    mov r14, rdx            # r14 = flat pointer
    
    xor r15, r15            # r15 = i (loop counter)
    
.loop_i:
    cmp r15, r12
    jge .done
    
    # Compute f_{i-1}, f_i, f_{i+1}
    # j = i-1
    mov rax, r15
    sub rax, 1
    call .compute_f_value
    movsd xmm0, xmm0        # f_{i-1}
    
    # j = i
    mov rax, r15
    call .compute_f_value
    movsd xmm1, xmm0        # f_i
    
    # j = i+1
    mov rax, r15
    add rax, 1
    call .compute_f_value
    movsd xmm2, xmm0        # f_{i+1}
    
    # Take minimum
    minsd xmm0, xmm1
    minsd xmm0, xmm2
    
    movsd [r14 + r15*8], xmm0
    
    inc r15
    jmp .loop_i
    
.done:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

# Compute f_j for cell j in rax
# Returns f_j in xmm0
.compute_f_value:
    push rax
    push rcx
    push rdx
    
    mov rbx, rax            # rbx = j
    
    # Cell addresses: cell k has offset (k+3)*7*8 in q array
    # Get indices for j-1, j, j+1, j-2, j+2
    
    # Load pressures
    # p_{j-1}
    mov rcx, rbx
    add rcx, 2
    imul rcx, 56            # 7*8
    movsd xmm3, [r13 + rcx + 32]  # offset 4*8 for pressure
    
    # p_j
    mov rcx, rbx
    add rcx, 3
    imul rcx, 56
    movsd xmm4, [r13 + rcx + 32]
    
    # p_{j+1}
    mov rcx, rbx
    add rcx, 4
    imul rcx, 56
    movsd xmm5, [r13 + rcx + 32]
    
    # p_{j-2}
    mov rcx, rbx
    add rcx, 1
    imul rcx, 56
    movsd xmm6, [r13 + rcx + 32]
    
    # p_{j+2}
    mov rcx, rbx
    add rcx, 5
    imul rcx, 56
    movsd xmm7, [r13 + rcx + 32]
    
    # Delta p_j = |p_{j+1} - p_{j-1}|
    movsd xmm8, xmm5
    subsd xmm8, xmm3
    call .absolute_value   # xmm8 = |xmm8|
    
    # |p_{j+2} - p_{j-2}|
    movsd xmm9, xmm7
    subsd xmm9, xmm6
    call .absolute_value   # xmm9 = |xmm9|
    
    # b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    movsd xmm10, [rip + eta_value]
    maxsd xmm10, xmm9
    movsd xmm11, xmm8
    divsd xmm11, xmm10     # b_j in xmm11
    
    # Load gamma_j
    mov rcx, rbx
    add rcx, 3
    imul rcx, 56
    movsd xmm12, [r13 + rcx + 40]  # offset 5*8 for gamma
    
    # Z_j = Delta p_j / (gamma_j * p_j)
    movsd xmm13, xmm8
    movsd xmm14, xmm4
    mulsd xmm14, xmm12
    divsd xmm13, xmm14     # Z_j in xmm13
    
    # a_j = max(0, min(1, (0.85 - b_j) / 0.5))
    movsd xmm15, [rip + point_85]
    subsd xmm15, xmm11
    divsd xmm15, [rip + point_25]
    movsd xmm0, [rip + one]
    minsd xmm15, xmm0
    movsd xmm0, [rip + zero]
    maxsd xmm15, xmm0      # a_j in xmm15
    
    # Check if u_{j+1} < u_{j-1}
    mov rcx, rbx
    add rcx, 2
    imul rcx, 56
    movsd xmm0, [r13 + rcx + 8]    # u_{j-1}, offset 1*8
    
    mov rcx, rbx
    add rcx, 4
    imul rcx, 56
    movsd xmm1, [r13 + rcx + 8]    # u_{j+1}
    
    comisd xmm1, xmm0
    jae .return_one        # if u_{j+1} >= u_{j-1}, return 1
    
    # u_{j+1} < u_{j-1}
    # f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5))
    movsd xmm2, [rip + point_75]
    subsd xmm2, xmm13
    divsd xmm2, [rip + point_25]
    movsd xmm0, [rip + one]
    minsd xmm2, xmm0
    maxsd xmm15, xmm2
    movsd xmm0, xmm15
    jmp .return_f
    
.return_one:
    movsd xmm0, [rip + one]
    
.return_f:
    pop rdx
    pop rcx
    pop rax
    ret

# Absolute value: |xmm8| -> xmm8
.absolute_value:
    andpd xmm8, [rip + abs_mask]
    ret
