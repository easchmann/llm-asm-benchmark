.section .rodata
.align 8
const_zero:     .double 0.0
const_one:      .double 1.0
const_1e99:     .double 1e-99
const_0_85:     .double 0.85
const_0_75:     .double 0.75
const_0_1:      .double 0.1
const_0_5:      .double 0.5

.section .text
.globl spark_flattening

spark_flattening:
    # rdi = n
    # rsi = q (pointer to cell data)
    # rdx = flat (output array)
    
    pushq %rbp
    movq %rsp, %rbp
    subq $48, %rsp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    xorq %r8, %r8          # i = 0
    
.loop_i:
    cmpq %rdi, %r8
    jge .done
    
    # m = 1.0
    movsd const_one(%rip), %xmm0
    
    movq $-1, %r9          # j_offset = -1
    
.loop_j:
    cmpq $1, %r9           # Fixed: was $2, should be $1
    jg .j_done
    
    movq %r8, %r10
    addq %r9, %r10         # j = i + j_offset
    
    movq %r10, %r11
    addq $3, %r11
    imulq $7, %r11         # base = 7 * (j + 3) in double units
    
    # d1 = |p[j+1] - p[j-1]|
    movsd 88(%rsi, %r11, 8), %xmm1    # p[j+1]
    movsd -24(%rsi, %r11, 8), %xmm2   # p[j-1]
    subsd %xmm2, %xmm1
    andpd const_abs_mask(%rip), %xmm1
    movsd %xmm1, -16(%rbp)  # Save d1
    
    # d2 = |p[j+2] - p[j-2]|
    movsd 144(%rsi, %r11, 8), %xmm3   # p[j+2]
    movsd -80(%rsi, %r11, 8), %xmm4   # p[j-2]
    subsd %xmm4, %xmm3
    andpd const_abs_mask(%rip), %xmm3
    
    # beta = d1 / max(d2, 1e-99)
    movsd const_1e99(%rip), %xmm4
    maxsd %xmm4, %xmm3     # d2 = max(d2, 1e-99)
    movsd -16(%rbp), %xmm1 # d1
    movsd %xmm1, %xmm4
    divsd %xmm3, %xmm4     # beta = d1 / max(d2, 1e-99)
    movsd %xmm4, -24(%rbp) # Save beta
    
    # z = d1 / (gamma[j] * p[j])
    movsd 32(%rsi, %r11, 8), %xmm5    # p[j]
    movsd 40(%rsi, %r11, 8), %xmm6    # gamma[j]
    mulsd %xmm6, %xmm5
    movsd -16(%rbp), %xmm1
    movsd %xmm1, %xmm3
    divsd %xmm5, %xmm3     # z = d1 / (gamma[j] * p[j])
    movsd %xmm3, -8(%rbp)  # Save z
    
    # f = max(0, min(1, (0.85 - beta) / 0.1))
    movsd const_0_85(%rip), %xmm4
    subsd -24(%rbp), %xmm4 # 0.85 - beta
    movsd const_0_1(%rip), %xmm5
    divsd %xmm5, %xmm4     # (0.85 - beta) / 0.1
    
    movsd const_one(%rip), %xmm5
    minsd %xmm5, %xmm4     # min(1, result)
    movsd const_zero(%rip), %xmm5
    maxsd %xmm5, %xmm4     # max(0, min(1, ...))
    
    # Check u[j+1] < u[j-1]
    movsd -48(%rsi, %r11, 8), %xmm6   # u[j-1]
    movsd 64(%rsi, %r11, 8), %xmm7    # u[j+1]
    
    comisd %xmm6, %xmm7    # Compare u[j+1] with u[j-1]
    jae .if_else           # If u[j+1] >= u[j-1], jump
    
    # u[j+1] < u[j-1]: f = max(f, min(1, (0.75 - z) / 0.5))
    movsd const_0_75(%rip), %xmm2
    subsd -8(%rbp), %xmm2  # 0.75 - z
    movsd const_0_5(%rip), %xmm3
    divsd %xmm3, %xmm2     # (0.75 - z) / 0.5
    
    movsd const_one(%rip), %xmm5
    minsd %xmm5, %xmm2     # min(1, result)
    maxsd %xmm4, %xmm2     # max(f, result)
    movsd %xmm2, %xmm4     # Update f
    
    jmp .if_done
    
.if_else:
    # f = 1
    movsd const_one(%rip), %xmm4
    
.if_done:
    # m = min(m, f)
    minsd %xmm4, %xmm0
    
    incq %r9
    jmp .loop_j
    
.j_done:
    # Store flat[i] = m
    movsd %xmm0, (%rdx, %r8, 8)
    
    incq %r8
    jmp .loop_i
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
    movq %rbp, %rsp
    popq %rbp
    retq

.section .rodata
.align 16
const_abs_mask: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
