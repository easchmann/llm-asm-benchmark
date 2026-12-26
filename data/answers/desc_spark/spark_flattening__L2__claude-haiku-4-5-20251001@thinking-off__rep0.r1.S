.globl spark_flattening

.section .rodata
.align 8
eta_value:
    .double 1e-99
point_85:
    .double 0.85
point_75:
    .double 0.75
point_50:
    .double 0.50
point_10:
    .double 0.10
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
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = q pointer
    mov %rdx, %r14            # r14 = flat pointer
    
    xor %r15, %r15            # r15 = i (loop counter)
    
.loop_i:
    cmp %r12, %r15
    jge .done
    
    # Compute f_{i-1}, f_i, f_{i+1}
    # j = i-1
    mov %r15, %rax
    sub $1, %rax
    call .compute_f_value
    movsd %xmm0, -8(%rbp)     # save f_{i-1}
    
    # j = i
    mov %r15, %rax
    call .compute_f_value
    movsd %xmm0, %xmm1        # f_i
    
    # j = i+1
    mov %r15, %rax
    add $1, %rax
    call .compute_f_value
    movsd %xmm0, %xmm2        # f_{i+1}
    
    # Take minimum: min(f_{i-1}, f_i, f_{i+1})
    movsd -8(%rbp), %xmm0     # f_{i-1}
    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    
    movsd %xmm0, (%r14, %r15, 8)
    
    add $1, %r15
    jmp .loop_i
    
.done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Compute f_j for cell j in rax
# Returns f_j in xmm0
.compute_f_value:
    push %rax
    push %rcx
    push %rdx
    
    mov %rax, %rbx            # rbx = j
    
    # Cell addresses: cell k has offset (k+3)*7*8 in q array
    # Pressure is at offset 4*8 = 32
    # X-velocity is at offset 1*8 = 8
    # Gamma is at offset 5*8 = 40
    
    # Load pressures
    # p_{j-1}
    mov %rbx, %rcx
    add $2, %rcx
    imul $56, %rcx            # 7*8
    movsd 32(%r13, %rcx), %xmm3
    
    # p_j
    mov %rbx, %rcx
    add $3, %rcx
    imul $56, %rcx
    movsd 32(%r13, %rcx), %xmm4
    
    # p_{j+1}
    mov %rbx, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd 32(%r13, %rcx), %xmm5
    
    # p_{j-2}
    mov %rbx, %rcx
    add $1, %rcx
    imul $56, %rcx
    movsd 32(%r13, %rcx), %xmm6
    
    # p_{j+2}
    mov %rbx, %rcx
    add $5, %rcx
    imul $56, %rcx
    movsd 32(%r13, %rcx), %xmm7
    
    # Delta p_j = |p_{j+1} - p_{j-1}|
    movsd %xmm5, %xmm8
    subsd %xmm3, %xmm8
    movsd abs_mask(%rip), %xmm9
    andpd %xmm9, %xmm8
    
    # |p_{j+2} - p_{j-2}|
    movsd %xmm7, %xmm9
    subsd %xmm6, %xmm9
    movsd abs_mask(%rip), %xmm10
    andpd %xmm10, %xmm9
    
    # b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    movsd eta_value(%rip), %xmm10
    maxsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11     # b_j in xmm11
    
    # Load gamma_j
    mov %rbx, %rcx
    add $3, %rcx
    imul $56, %rcx
    movsd 40(%r13, %rcx), %xmm12  # gamma_j
    
    # Z_j = Delta p_j / (gamma_j * p_j)
    movsd %xmm8, %xmm13
    movsd %xmm4, %xmm14
    mulsd %xmm12, %xmm14
    divsd %xmm14, %xmm13     # Z_j in xmm13
    
    # a_j = max(0, min(1, (0.85 - b_j) / 0.10))
    movsd point_85(%rip), %xmm15
    subsd %xmm11, %xmm15
    movsd point_10(%rip), %xmm0
    divsd %xmm0, %xmm15
    movsd one(%rip), %xmm0
    minsd %xmm0, %xmm15
    movsd zero(%rip), %xmm0
    maxsd %xmm0, %xmm15      # a_j in xmm15
    
    # Check if u_{j+1} < u_{j-1}
    mov %rbx, %rcx
    add $2, %rcx
    imul $56, %rcx
    movsd 8(%r13, %rcx), %xmm0    # u_{j-1}, offset 1*8
    
    mov %rbx, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd 8(%r13, %rcx), %xmm1    # u_{j+1}
    
    comisd %xmm0, %xmm1
    jae .return_one        # if u_{j+1} >= u_{j-1}, return 1
    
    # u_{j+1} < u_{j-1}
    # f_j = max(a_j, min(1, (0.75 - Z_j) / 0.50))
    movsd point_75(%rip), %xmm2
    subsd %xmm13, %xmm2
    movsd point_50(%rip), %xmm0
    divsd %xmm0, %xmm2
    movsd one(%rip), %xmm0
    minsd %xmm0, %xmm2
    maxsd %xmm2, %xmm15
    movsd %xmm15, %xmm0
    jmp .return_f
    
.return_one:
    movsd one(%rip), %xmm0
    
.return_f:
    pop %rdx
    pop %rcx
    pop %rax
    ret
