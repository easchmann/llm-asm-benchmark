.section .rodata
.align 16
abs_mask: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.align 8
eta_val: .double 1e-99
const_085: .double 0.85
const_075: .double 0.75
const_025: .double 0.25
const_01: .double 0.1
const_05: .double 0.5
const_1: .double 1.0
const_0: .double 0.0

.section .text
.globl spark_flattening
.type spark_flattening, @function

spark_flattening:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12     # n
    mov %rsi, %r13     # q
    mov %rdx, %r14     # flat
    xor %r15, %r15     # i = 0
    
.loop_i:
    cmp %r12, %r15
    jge .done
    
    mov %r15, %rcx     # i
    
    # Compute f_{i-1}
    lea -1(%rcx), %rax
    call compute_f
    movsd %xmm0, %xmm3
    
    # Compute f_i
    mov %rcx, %rax
    call compute_f
    movsd %xmm0, %xmm4
    
    # Compute f_{i+1}
    lea 1(%rcx), %rax
    call compute_f
    movsd %xmm0, %xmm5
    
    # flat[i] = min(f_{i-1}, f_i, f_{i+1})
    minsd %xmm4, %xmm3
    minsd %xmm5, %xmm3
    
    movsd %xmm3, (%r14,%r15,8)
    
    inc %r15
    jmp .loop_i
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# Compute f_j for cell j
# Input: rax = j
# Output: xmm0 = f_j
compute_f:
    push %rbx
    push %rcx
    push %rdx
    
    mov %rax, %rbx     # j
    
    # Offset to p_j: 56*j + 200
    mov %rbx, %rax
    imul $56, %rax
    add $200, %rax
    
    # Load pressures
    movsd (%r13,%rax,1), %xmm1       # p_j
    movsd -56(%r13,%rax,1), %xmm2    # p_{j-1}
    movsd 56(%r13,%rax,1), %xmm3     # p_{j+1}
    movsd -112(%r13,%rax,1), %xmm4   # p_{j-2}
    movsd 112(%r13,%rax,1), %xmm5    # p_{j+2}
    
    # Delta p = |p_{j+1} - p_{j-1}|
    subsd %xmm2, %xmm3
    andpd abs_mask(%rip), %xmm3
    movsd %xmm3, %xmm6
    
    # |p_{j+2} - p_{j-2}|
    subsd %xmm4, %xmm5
    andpd abs_mask(%rip), %xmm5
    
    # b = Delta p / max(eta, |p_{j+2} - p_{j-2}|)
    movsd eta_val(%rip), %xmm4
    maxsd %xmm5, %xmm4
    movsd %xmm6, %xmm0
    divsd %xmm4, %xmm0
    
    # Z = Delta p / (gamma_j * p_j)
    mov %rbx, %rcx
    imul $56, %rcx
    add $208, %rcx
    movsd (%r13,%rcx,1), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm6, %xmm4
    divsd %xmm2, %xmm4
    
    # a = max(0, min(1, (0.85 - b) / 0.1))
    movsd const_085(%rip), %xmm5
    subsd %xmm0, %xmm5
    divsd const_01(%rip), %xmm5
    movsd const_1(%rip), %xmm6
    minsd %xmm5, %xmm6
    movsd const_0(%rip), %xmm7
    maxsd %xmm7, %xmm6
    
    # Check if u_{j+1} < u_{j-1}
    mov %rbx, %rcx
    imul $56, %rcx
    add $176, %rcx
    
    movsd -56(%r13,%rcx,1), %xmm1    # u_{j-1}
    movsd 56(%r13,%rcx,1), %xmm2     # u_{j+1}
    
    comisd %xmm1, %xmm2
    jae .else_f
    
    # if u_{j+1} < u_{j-1}: f = max(a, min(1, (0.75 - Z) / 0.5))
    movsd const_075(%rip), %xmm5
    subsd %xmm4, %xmm5
    divsd const_05(%rip), %xmm5
    movsd const_1(%rip), %xmm7
    minsd %xmm5, %xmm7
    maxsd %xmm7, %xmm6
    movsd %xmm6, %xmm0
    jmp .end_f
    
.else_f:
    # else: f = 1
    movsd const_1(%rip), %xmm0
    
.end_f:
    pop %rdx
    pop %rcx
    pop %rbx
    ret
