.section .rodata
.align 16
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
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $24, %rsp
    
    movq %rdi, %r12          # n
    movq %rsi, %r13          # q
    movq %rdx, %r14          # flat
    
    xorq %r15, %r15          # i = 0
    
.loop_i:
    cmpq %r12, %r15
    jge .done
    
    # Compute f_{i-1}
    movq %r15, %rax
    subq $1, %rax
    call .compute_f_j
    movsd %xmm0, (%rsp)
    
    # Compute f_i
    movq %r15, %rax
    call .compute_f_j
    movsd %xmm0, 8(%rsp)
    
    # Compute f_{i+1}
    movq %r15, %rax
    addq $1, %rax
    call .compute_f_j
    movsd %xmm0, 16(%rsp)
    
    # Find minimum
    movsd (%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 16(%rsp), %xmm2
    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    
    # Store result
    movsd %xmm0, (%r14,%r15,8)
    
    incq %r15
    jmp .loop_i
    
.done:
    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

# Compute f_j where j is in rax
# Uses r13 (q) as global
# Returns result in xmm0
.compute_f_j:
    # Compute cell offset: 56*j + 168
    imulq $56, %rax
    addq $168, %rax          # rax = base offset for cell j
    
    # Get p_{j-1}, p_{j+1}, p_{j-2}, p_{j+2}
    movsd -24(%r13,%rax), %xmm1    # p_{j-1}
    movsd 88(%r13,%rax), %xmm2     # p_{j+1}
    
    # Delta_p = |p_{j+1} - p_{j-1}|
    subsd %xmm1, %xmm2
    andpd const_abs_mask(%rip), %xmm2
    movsd %xmm2, %xmm3     # xmm3 = Delta_p
    
    movsd -80(%r13,%rax), %xmm4   # p_{j-2}
    movsd 144(%r13,%rax), %xmm5   # p_{j+2}
    
    # |p_{j+2} - p_{j-2}|
    subsd %xmm4, %xmm5
    andpd const_abs_mask(%rip), %xmm5
    
    # max(eta, |p_{j+2} - p_{j-2}|)
    movsd eta(%rip), %xmm6
    maxsd %xmm5, %xmm6
    
    # b_j = Delta_p / max(eta, |p_{j+2} - p_{j-2}|)
    movsd %xmm3, %xmm0
    divsd %xmm6, %xmm0
    movsd %xmm0, %xmm4     # xmm4 = b_j
    
    # Get gamma_j and p_j
    movsd 40(%r13,%rax), %xmm5         # gamma_j
    movsd 32(%r13,%rax), %xmm6         # p_j
    
    # Z_j = Delta_p / (gamma_j * p_j)
    mulsd %xmm6, %xmm5
    movsd %xmm3, %xmm0
    divsd %xmm5, %xmm0
    movsd %xmm0, %xmm7     # xmm7 = Z_j
    
    # a_j = max(0, min(1, (0.85 - b_j) / 0.1))
    movsd const_0p85(%rip), %xmm0
    subsd %xmm4, %xmm0
    movsd const_0p1(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd const_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    pxor %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, %xmm6     # xmm6 = a_j
    
    # Get u_{j-1} and u_{j+1}
    movsd -48(%r13,%rax), %xmm0     # u_{j-1}
    movsd 64(%r13,%rax), %xmm1      # u_{j+1}
    
    # If u_{j+1} >= u_{j-1}, jump to .u_not_less
    comisd %xmm0, %xmm1
    jge .u_not_less
    
    # Compute f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5))
    movsd const_0p75(%rip), %xmm0
    subsd %xmm7, %xmm0
    movsd const_0p5(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd const_1(%rip), %xmm1
    minsd %xmm1, %xmm0
    maxsd %xmm6, %xmm0
    retq
    
.u_not_less:
    # f_j = 1
    movsd const_1(%rip), %xmm0
    retq
