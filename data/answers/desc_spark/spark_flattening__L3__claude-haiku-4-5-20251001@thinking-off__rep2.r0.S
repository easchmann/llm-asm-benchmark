.globl spark_flattening

spark_flattening:
    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = flat
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    test rdi, rdi
    jle .Ldone
    
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = q
    mov r14, rdx        # r14 = flat
    xor r15, r15        # r15 = i
    
.Lloop_i:
    cmp r15, r12
    jge .Ldone
    
    movsd xmm0, [rel .L_one]  # min_value = 1.0
    
    mov rcx, r15
    sub rcx, 1          # j = i - 1
    
.Lloop_j:
    cmp rcx, r15
    jg .Lstore_result
    
    # Process cell j (in rcx)
    # Calculate offsets
    mov rax, rcx
    add rax, 3
    imul rax, 7         # offset for cell j in units of doubles
    
    # Get values for cell j
    mov rbx, rax
    imul rbx, 8
    movsd xmm1, [r13 + rbx + 32]  # p[j]
    movsd xmm2, [r13 + rbx + 8]   # v[j]
    movsd xmm3, [r13 + rbx + 40]  # gamma[j]
    
    # Get p[j-1]
    mov rbx, rcx
    sub rbx, 1
    add rbx, 3
    imul rbx, 7
    imul rbx, 8
    movsd xmm4, [r13 + rbx + 32]  # p[j-1]
    
    # Get p[j+1] and v[j+1]
    mov rbx, rcx
    add rbx, 1
    add rbx, 3
    imul rbx, 7
    imul rbx, 8
    movsd xmm5, [r13 + rbx + 32]  # p[j+1]
    movsd xmm6, [r13 + rbx + 8]   # v[j+1]
    
    # Get v[j-1]
    mov rbx, rcx
    sub rbx, 1
    add rbx, 3
    imul rbx, 7
    imul rbx, 8
    movsd xmm7, [r13 + rbx + 8]   # v[j-1]
    
    # Get p[j-2]
    mov rbx, rcx
    sub rbx, 2
    add rbx, 3
    imul rbx, 7
    imul rbx, 8
    movsd xmm8, [r13 + rbx + 32]  # p[j-2]
    
    # Get p[j+2]
    mov rbx, rcx
    add rbx, 2
    add rbx, 3
    imul rbx, 7
    imul rbx, 8
    movsd xmm9, [r13 + rbx + 32]  # p[j+2]
    
    # d = |p[j+1] - p[j-1]|
    movsd xmm10, xmm5
    subsd xmm10, xmm4
    andpd xmm10, [rel .L_abs_mask]
    
    # denominator = |p[j+2] - p[j-2]|
    movsd xmm11, xmm9
    subsd xmm11, xmm8
    andpd xmm11, [rel .L_abs_mask]
    
    # Clamp denominator
    maxsd xmm11, [rel .L_min_denom]
    
    # beta = d / denominator
    movsd xmm12, xmm10
    divsd xmm12, xmm11
    
    # z = d / (gamma * p[j])
    movsd xmm13, xmm3
    mulsd xmm13, xmm1
    movsd xmm14, xmm10
    divsd xmm14, xmm13
    
    # Check: v[j+1] < v[j-1]?
    comisd xmm6, xmm7
    jae .Lelse_case
    
    # True case: compute max((0.85-beta)/0.1, (0.75-z)/0.5) clamped
    movsd xmm4, [rel .L_085]
    subsd xmm4, xmm12
    divsd xmm4, [rel .L_010]
    maxsd xmm4, [rel .L_zero]
    minsd xmm4, [rel .L_one]
    
    movsd xmm5, [rel .L_075]
    subsd xmm5, xmm14
    divsd xmm5, [rel .L_050]
    minsd xmm5, [rel .L_one]
    maxsd xmm5, [rel .L_zero]
    
    maxsd xmm4, xmm5
    jmp .Lupdate_min
    
.Lelse_case:
    # value = 1.0
    movsd xmm4, [rel .L_one]
    
.Lupdate_min:
    minsd xmm0, xmm4
    
    inc rcx
    jmp .Lloop_j
    
.Lstore_result:
    mov rax, r15
    movsd [r14 + rax*8], xmm0
    
    inc r15
    jmp .Lloop_i
    
.Ldone:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 16
.L_zero:
    .double 0.0
.L_one:
    .double 1.0
.L_010:
    .double 0.1
.L_050:
    .double 0.5
.L_075:
    .double 0.75
.L_085:
    .double 0.85
.L_min_denom:
    .double 1e-99
.L_abs_mask:
    .quad 0x7fffffffffffffff
