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
    
    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = q pointer
    mov %rdx, %r14            # r14 = flat pointer
    
    xor %r15, %r15            # r15 = i (loop counter)
    
.loop_i:
    cmp %r12, %r15
    jge .done
    
    # Compute f_{i-1}, f_i, f_{i+1}
    
    # j = i-1
    mov %r15, %rdi
    sub $1, %rdi
    call .compute_f_value
    movsd %xmm0, %xmm8        # save f_{i-1} in xmm8
    
    # j = i
    mov %r15, %rdi
    call .compute_f_value
    movsd %xmm0, %xmm9        # save f_i in xmm9
    
    # j = i+1
    mov %r15, %rdi
    add $1, %rdi
    call .compute_f_value
    movsd %xmm0, %xmm10       # save f_{i+1} in xmm10
    
    # Take minimum: min(f_{i-1}, f_i, f_{i+1})
    movsd %xmm8, %xmm0
    minsd %xmm9, %xmm0
    minsd %xmm10, %xmm0
    
    movsd %xmm0, (%r14, %r15, 8)
    
    add $1, %r15
    jmp .loop_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# Compute f_j for cell j in rdi
# Returns f_j in xmm0
# Preserves r12, r13, r14, r15
.compute_f_value:
    push %rax
    push %rbx
    push %rcx
    push %rdx
    
    mov %rdi, %rbx            # rbx = j
    
    # Helper: get address of cell k
    # cell k: offset = (k+3)*7*8 = (k+3)*56
    
    # Load p_{j-1} at cell j-1
    mov %rbx, %rcx
    sub $1, %rcx
    add $3, %rcx              # (j-1+3) = (j+2)
    imul $56, %rcx
    movsd 32(%r13, %rcx), %xmm3
    
    # Load p_j at cell j
    mov %rbx, %rcx
    add $3, %rcx              # (j+3)
    imul $56, %rcx
    movsd 32(%r13, %rcx), %xmm4
    
    # Load p_{j+1} at cell j+1
    mov %rbx, %rcx
    add $1, %rcx
    add $3, %rcx              # (j+1+3) = (j+4)
    imul $56, %rcx
    movsd 32(%r13, %rcx), %xmm5
    
    # Load p_{j-2} at cell j-2
    mov %rbx, %rcx
    sub $2, %rcx
    add $3, %rcx              # (j-2+3) = (j+1)
    imul $56, %rcx
    movsd 32(%r13, %rcx), %xmm6
    
    # Load p_{j+2} at cell j+2
    mov %rbx, %rcx
    add $2, %rcx
    add $3, %rcx              # (j+2+3) = (j+5)
    imul $56, %rcx
    movsd 32(%r13, %rcx), %xmm7
    
    # Delta p_j = |p_{j+1} - p_{j-1}|
    movsd %xmm5, %xmm11
    subsd %xmm3, %xmm11
    # Take absolute value
    movsd %xmm11, %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    comisd %xmm1, %xmm0
    jae .abs1_done
    movsd %xmm1, %xmm0
.abs1_done:
    movsd %xmm0, %xmm11       # Delta p_j in xmm11
    
    # |p_{j+2} - p_{j-2}|
    movsd %xmm7, %xmm0
    subsd %xmm6, %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    comisd %xmm1, %xmm0
    jae .abs2_done
    movsd %xmm1, %xmm0
.abs2_done:
    movsd %xmm0, %xmm12       # |p_{j+2} - p_{j-2}| in xmm12
    
    # b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    movsd eta_value(%rip), %xmm0
    maxsd %xmm12, %xmm0
    movsd %xmm11, %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, %xmm11       # b_j in xmm11
    
    # Load gamma_j at cell j
    mov %rbx, %rcx
    add $3, %rcx
    imul $56, %rcx
    movsd 40(%r13, %rcx), %xmm12  # gamma_j
    
    # Z_j = Delta p_j / (gamma_j * p_j)
    movsd %xmm11, %xmm0
    movsd %xmm4, %xmm1
    mulsd %xmm12, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, %xmm13       # Z_j in xmm13
    
    # a_j = max(0, min(1, (0.85 - b_j) / 0.10))
    movsd point_85(%rip), %xmm0
    subsd %xmm11, %xmm0
    movsd point_10(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd one(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd zero(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, %xmm14       # a_j in xmm14
    
    # Load u_{j-1} and u_{j+1}
    mov %rbx, %rcx
    sub $1, %rcx
    add $3, %rcx
    imul $56, %rcx
    movsd 8(%r13, %rcx), %xmm0    # u_{j-1}
    
    mov %rbx, %rcx
    add $1, %rcx
    add $3, %rcx
    imul $56, %rcx
    movsd 8(%r13, %rcx), %xmm1    # u_{j+1}
    
    comisd %xmm0, %xmm1
    jae .return_one        # if u_{j+1} >= u_{j-1}, return 1
    
    # u_{j+1} < u_{j-1}
    # f_j = max(a_j, min(1, (0.75 - Z_j) / 0.50))
    movsd point_75(%rip), %xmm0
    subsd %xmm13, %xmm0
    movsd point_50(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd one(%rip), %xmm1
    minsd %xmm1, %xmm0
    maxsd %xmm14, %xmm0
    jmp .compute_f_return
    
.return_one:
    movsd one(%rip), %xmm0
    
.compute_f_return:
    pop %rdx
    pop %rcx
    pop %rbx
    pop %rax
    ret
