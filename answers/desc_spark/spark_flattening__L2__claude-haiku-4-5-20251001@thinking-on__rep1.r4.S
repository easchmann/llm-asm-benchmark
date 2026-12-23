.section .rodata
.align 16
sign_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 8
eta_const:
    .double 1e-99
const_085:
    .double 0.85
const_075:
    .double 0.75
const_01:
    .double 0.1
const_05:
    .double 0.5
const_1:
    .double 1.0
const_0:
    .double 0.0

.section .text
.globl spark_flattening
.type spark_flattening, @function

spark_flattening:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    mov %rdi, %r12        # n
    mov %rsi, %r13        # q
    mov %rdx, %r14        # flat
    xor %r15, %r15        # i = 0
    
.Lmain_loop:
    cmp %r12, %r15
    jge .Ldone
    
    # Compute f_{i-1}
    mov %r15, %rax
    sub $1, %rax
    call .Lcompute_f
    movsd %xmm0, -8(%rsp)
    
    # Compute f_i
    mov %r15, %rax
    call .Lcompute_f
    movsd %xmm0, -16(%rsp)
    
    # Compute f_{i+1}
    mov %r15, %rax
    add $1, %rax
    call .Lcompute_f
    
    # Now %xmm0 = f_{i+1}, compute min with the other two
    movsd -8(%rsp), %xmm1   # f_{i-1}
    minsd %xmm0, %xmm1
    movsd -16(%rsp), %xmm2  # f_i
    minsd %xmm1, %xmm2
    
    # flat[i] = min
    movsd %xmm2, (%r14, %r15, 8)
    
    inc %r15
    jmp .Lmain_loop
    
.Ldone:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# compute_f(j in %rax) -> result in %xmm0
.Lcompute_f:
    push %rbx
    push %r12
    
    mov %rax, %rbx        # j
    
    # Calculate base offset for cell j: 56*j + 200 (pressure)
    mov %rbx, %rcx
    imul $56, %rcx
    add $200, %rcx
    
    # Load pressures: p_j, p_{j-1}, p_{j+1}, p_{j-2}, p_{j+2}
    movsd (%r13, %rcx), %xmm0      # p_j
    movsd -56(%r13, %rcx), %xmm1   # p_{j-1}
    movsd 56(%r13, %rcx), %xmm2    # p_{j+1}
    movsd -112(%r13, %rcx), %xmm3  # p_{j-2}
    movsd 112(%r13, %rcx), %xmm4   # p_{j+2}
    
    # Delta p_j = |p_{j+1} - p_{j-1}|
    subsd %xmm1, %xmm2
    andpd sign_mask(%rip), %xmm2
    movsd %xmm2, %xmm5            # Delta p_j in xmm5
    
    # |p_{j+2} - p_{j-2}|
    subsd %xmm3, %xmm4
    andpd sign_mask(%rip), %xmm4
    
    # b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    movsd eta_const(%rip), %xmm3
    maxsd %xmm4, %xmm3
    movsd %xmm5, %xmm6
    divsd %xmm3, %xmm6            # b_j in xmm6
    
    # Z_j = Delta p_j / (gamma_j * p_j)
    mov %rbx, %rcx
    imul $56, %rcx
    add $208, %rcx                 # gamma offset
    movsd (%r13, %rcx), %xmm3      # gamma_j
    mulsd %xmm0, %xmm3            # gamma_j * p_j
    movsd %xmm5, %xmm7
    divsd %xmm3, %xmm7            # Z_j in xmm7
    
    # a_j = max(0, min(1, (0.85 - b_j) / 0.1))
    movsd const_085(%rip), %xmm3   # 0.85
    subsd %xmm6, %xmm3            # 0.85 - b_j
    movsd const_01(%rip), %xmm4    # 0.1
    divsd %xmm4, %xmm3
    movsd const_1(%rip), %xmm4     # 1.0
    minsd %xmm3, %xmm4
    movsd const_0(%rip), %xmm3     # 0.0
    maxsd %xmm3, %xmm4            # a_j in xmm4
    
    # Load velocities u_{j-1}, u_{j+1} (offset 176)
    mov %rbx, %rcx
    imul $56, %rcx
    add $176, %rcx
    movsd -56(%r13, %rcx), %xmm2   # u_{j-1}
    movsd 56(%r13, %rcx), %xmm3    # u_{j+1}
    
    # Check if u_{j+1} < u_{j-1}
    comisd %xmm2, %xmm3
    jae .Lf_else
    
    # u_{j+1} < u_{j-1}: compute f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5))
    movsd const_075(%rip), %xmm2   # 0.75
    subsd %xmm7, %xmm2            # 0.75 - Z_j
    movsd const_05(%rip), %xmm3    # 0.5
    divsd %xmm3, %xmm2
    movsd const_1(%rip), %xmm3     # 1.0
    minsd %xmm2, %xmm3
    maxsd %xmm4, %xmm3            # max(a_j, ...)
    movsd %xmm3, %xmm0
    jmp .Lf_done
    
.Lf_else:
    # u_{j+1} >= u_{j-1}: f_j = 1
    movsd const_1(%rip), %xmm0     # 1.0
    
.Lf_done:
    pop %r12
    pop %rbx
    ret
