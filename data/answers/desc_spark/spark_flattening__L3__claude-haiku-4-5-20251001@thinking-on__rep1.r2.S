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
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rsp, %rbp
    subq $32, %rsp
    
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = q
    movq %rdx, %r14        # r14 = flat
    xorq %r15, %r15        # r15 = i (loop counter)
    
.loop_i:
    cmpq %r12, %r15
    jge .end_loop_i
    
    # Compute value for j = i-1
    movq %r15, %rax
    subq $1, %rax
    call .compute_value
    movsd %xmm0, (%rsp)
    
    # Compute value for j = i
    movq %r15, %rax
    call .compute_value
    movsd %xmm0, 8(%rsp)
    
    # Compute value for j = i+1
    movq %r15, %rax
    addq $1, %rax
    call .compute_value
    movsd %xmm0, 16(%rsp)
    
    # flat[i] = min of three values
    movsd (%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 16(%rsp), %xmm2
    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    
    movsd %xmm0, (%r14,%r15,8)
    
    incq %r15
    jmp .loop_i
    
.end_loop_i:
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# Helper: compute flattening value for cell j
# Arguments: rax = j, r13 = q
# Returns: xmm0 = value in [0, 1]
.compute_value:
    pushq %rbx          # Preserve rbx (callee-saved)
    movq %rax, %rbx
    imulq $56, %rbx     # rbx = base offset 56*j
    
    # Load pressures
    movsd 88(%r13,%rbx), %xmm0    # p[j-2]
    movsd 144(%r13,%rbx), %xmm1   # p[j-1]
    movsd 200(%r13,%rbx), %xmm2   # p[j]
    movsd 256(%r13,%rbx), %xmm3   # p[j+1]
    movsd 312(%r13,%rbx), %xmm4   # p[j+2]
    
    # d = |p[j+1] - p[j-1]|
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    andpd const_sign_mask(%rip), %xmm5
    
    # delta = |p[j+2] - p[j-2]|
    movsd %xmm4, %xmm6
    subsd %xmm0, %xmm6
    andpd const_sign_mask(%rip), %xmm6
    
    # delta = max(delta, 1e-99)
    maxsd const_1e_minus_99(%rip), %xmm6
    
    # beta = d / delta
    movsd %xmm5, %xmm7
    divsd %xmm6, %xmm7
    
    # z = d / (gamma[j] * p[j])
    movsd 208(%r13,%rbx), %xmm8   # gamma[j]
    mulsd %xmm2, %xmm8            # gamma[j] * p[j]
    movsd %xmm5, %xmm9
    divsd %xmm8, %xmm9
    
    # Load velocities
    movsd 120(%r13,%rbx), %xmm10  # v[j-1]
    movsd 232(%r13,%rbx), %xmm11  # v[j+1]
    
    # Check if v[j+1] < v[j-1]
    comisd %xmm10, %xmm11
    jae .value_is_1
    
    # v[j+1] < v[j-1]: compute max of two terms
    # term1 = clamp((0.85 - beta) / 0.1, 0, 1)
    movsd const_0p85(%rip), %xmm0
    subsd %xmm7, %xmm0
    divsd const_0p1(%rip), %xmm0
    maxsd const_0p0(%rip), %xmm0
    minsd const_1p0(%rip), %xmm0
    
    # term2 = min((0.75 - z) / 0.5, 1)
    movsd const_0p75(%rip), %xmm1
    subsd %xmm9, %xmm1
    divsd const_0p5(%rip), %xmm1
    minsd const_1p0(%rip), %xmm1
    
    # value = max(term1, term2)
    maxsd %xmm1, %xmm0
    jmp .compute_value_done
    
.value_is_1:
    movsd const_1p0(%rip), %xmm0
    
.compute_value_done:
    popq %rbx          # Restore rbx
    ret
