.globl spark_flattening

spark_flattening:
    # rdi = n, rsi = q (ptr), rdx = flat (ptr)
    pushq %rbp
    pushq %r12
    movq %rsp, %rbp
    
    xorq %r10, %r10             # i = 0
    
.loop_i:
    cmpq %rdi, %r10
    jge .done_i
    
    movsd const_1p0(%rip), %xmm0  # flat[i] = 1.0
    
    movq %r10, %r11
    subq $1, %r11               # j = i - 1
    movq %r10, %r12
    addq $2, %r12               # r12 = i + 2 (end condition)
    
.loop_j:
    cmpq %r12, %r11
    jge .end_j                  # j >= i + 2, exit loop
    
    # Compute d = |p[j+1] - p[j-1]|
    movq %r11, %rax
    subq $1, %rax
    imulq $56, %rax
    addq $200, %rax
    movsd (%rsi, %rax), %xmm1   # p[j-1]
    
    movq %r11, %rax
    addq $1, %rax
    imulq $56, %rax
    addq $200, %rax
    movsd (%rsi, %rax), %xmm2   # p[j+1]
    
    subsd %xmm1, %xmm2          # xmm2 = p[j+1] - p[j-1]
    movsd %xmm2, %xmm3
    andpd const_abs_mask(%rip), %xmm3  # xmm3 = |d|
    
    # Compute |p[j+2] - p[j-2]|
    movq %r11, %rax
    subq $2, %rax
    imulq $56, %rax
    addq $200, %rax
    movsd (%rsi, %rax), %xmm1   # p[j-2]
    
    movq %r11, %rax
    addq $2, %rax
    imulq $56, %rax
    addq $200, %rax
    movsd (%rsi, %rax), %xmm2   # p[j+2]
    
    subsd %xmm1, %xmm2
    andpd const_abs_mask(%rip), %xmm2
    
    # beta = d / max(|p[j+2] - p[j-2]|, 1e-99)
    movsd const_1e_99(%rip), %xmm4
    maxsd %xmm2, %xmm4
    movsd %xmm3, %xmm5
    divsd %xmm4, %xmm5          # xmm5 = beta
    
    # Compute z = d / (gamma[j] * p[j])
    movq %r11, %rax
    imulq $56, %rax
    movsd 208(%rsi, %rax), %xmm1  # gamma[j]
    movsd 200(%rsi, %rax), %xmm2  # p[j]
    mulsd %xmm2, %xmm1
    movsd %xmm3, %xmm6
    divsd %xmm1, %xmm6          # xmm6 = z
    
    # Load v[j-1] and v[j+1]
    movq %r11, %rax
    subq $1, %rax
    imulq $56, %rax
    addq $176, %rax
    movsd (%rsi, %rax), %xmm1   # v[j-1]
    
    movq %r11, %rax
    addq $1, %rax
    imulq $56, %rax
    addq $176, %rax
    movsd (%rsi, %rax), %xmm2   # v[j+1]
    
    # Check if v[j+1] < v[j-1]
    comisd %xmm1, %xmm2
    jae .else_case
    
    # v[j+1] < v[j-1]: compute max(clamp((0.85-beta)/0.1, 0, 1), min((0.75-z)/0.5, 1))
    movsd const_0p85(%rip), %xmm7
    subsd %xmm5, %xmm7
    divsd const_0p1(%rip), %xmm7
    
    # Clamp to [0, 1]
    xorpd %xmm4, %xmm4
    maxsd %xmm4, %xmm7
    movsd const_1p0(%rip), %xmm4
    minsd %xmm4, %xmm7
    
    # (0.75 - z) / 0.5, capped at 1
    movsd const_0p75(%rip), %xmm8
    subsd %xmm6, %xmm8
    divsd const_0p5(%rip), %xmm8
    movsd const_1p0(%rip), %xmm4
    minsd %xmm4, %xmm8
    
    # max of the two
    maxsd %xmm8, %xmm7
    jmp .update_flat
    
.else_case:
    movsd const_1p0(%rip), %xmm7
    
.update_flat:
    # flat[i] = min(flat[i], value)
    minsd %xmm7, %xmm0
    
    # Next j
    incq %r11
    jmp .loop_j
    
.end_j:
    # Store flat[i]
    movsd %xmm0, (%rdx, %r10, 8)
    
    # Next i
    incq %r10
    jmp .loop_i
    
.done_i:
    popq %r12
    popq %rbp
    retq

.section .rodata
.align 16
const_0p85: .double 0.85
const_0p75: .double 0.75
const_0p1: .double 0.1
const_0p5: .double 0.5
const_1e_99: .double 1e-99
const_1p0: .double 1.0
const_abs_mask: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
