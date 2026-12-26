.section .rodata
.align 8
const_one:      .double 1.0
const_zero:     .double 0.0
const_1e99:     .double 1e-99
const_0_85:     .double 0.85
const_0_75:     .double 0.75
const_0_1:      .double 0.1
const_0_5:      .double 0.5

.align 16
abs_mask:       .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_flattening

spark_flattening:
    # rdi = n
    # rsi = q (pressure/velocity/gamma data)
    # rdx = flat (output array)
    
    pushq %rbp
    movq %rsp, %rbp
    subq $32, %rsp
    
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
    cmpq $2, %r9
    jg .j_done
    
    movq %r8, %r10
    addq %r9, %r10         # j = i + j_offset
    
    movq %r10, %r11
    addq $3, %r11
    imulq $7, %r11         # base = 7 * (j + 3)
    
    # d1 = |p[j+1] - p[j-1]|
    movsd 88(%rsi, %r11, 8), %xmm1    # p[j+1] at base + 11
    movsd -24(%rsi, %r11, 8), %xmm2   # p[j-1] at base - 3
    
    subsd %xmm2, %xmm1
    
    # Absolute value of d1
    movapd abs_mask(%rip), %xmm2
    andpd %xmm2, %xmm1
    movsd %xmm1, -16(%rbp)  # Save d1 to stack
    
    # d2 = |p[j+2] - p[j-2]|
    movsd 144(%rsi, %r11, 8), %xmm3   # p[j+2] at base + 18
    movsd -80(%rsi, %r11, 8), %xmm4   # p[j-2] at base - 10
    
    subsd %xmm4, %xmm3
    andpd %xmm2, %xmm3  # Absolute value
    
    # beta = d1 / max(d2, 1e-99)
    movsd const_1e99(%rip), %xmm4
    comisd %xmm4, %xmm3
    jae .beta_ok
    movsd %xmm4, %xmm3
    
.beta_ok:
    movsd -16(%rbp), %xmm1  # d1
    divsd %xmm3, %xmm1
    movsd %xmm1, -24(%rbp)  # Save beta
    
    # z = d1 / (gamma[j] * p[j])
    movsd 32(%rsi, %r11, 8), %xmm5    # p[j] at base + 4
    movsd 40(%rsi, %r11, 8), %xmm6    # gamma[j] at base + 5
    
    mulsd %xmm6, %xmm5  # gamma[j] * p[j]
    movsd -16(%rbp), %xmm1  # d1
    divsd %xmm5, %xmm1
    movsd %xmm1, -8(%rbp)   # Save z
    
    # f = max(0, min(1, (0.85 - beta) / 0.1))
    movsd const_0_85(%rip), %xmm4
    movsd -24(%rbp), %xmm5  # beta
    subsd %xmm5, %xmm4  # 0.85 - beta
    
    movsd const_0_1(%rip), %xmm5
    divsd %xmm5, %xmm4  # (0.85 - beta) / 0.1
    
    # min(1, result) in xmm4
    movsd const_one(%rip), %xmm5
    comisd %xmm4, %xmm5
    jae .fmin1_ok
    movsd %xmm5, %xmm4
    
.fmin1_ok:
    # max(0, result) in xmm4
    movsd const_zero(%rip), %xmm5
    comisd %xmm5, %xmm4
    jbe .fmax0_ok
    movsd %xmm5, %xmm4
    
.fmax0_ok:
    # xmm4 = f
    
    # Check u[j+1] < u[j-1]
    movsd -48(%rsi, %r11, 8), %xmm6   # u[j-1] at base - 6
    movsd 64(%rsi, %r11, 8), %xmm7    # u[j+1] at base + 8
    
    comisd %xmm6, %xmm7  # Compare u[j+1] with u[j-1]
    jae .if_else
    
    # u[j+1] < u[j-1]: f = max(f, min(1, (0.75 - z) / 0.5))
    movsd const_0_75(%rip), %xmm2
    movsd -8(%rbp), %xmm3   # z
    subsd %xmm3, %xmm2  # 0.75 - z
    
    movsd const_0_5(%rip), %xmm3
    divsd %xmm3, %xmm2  # (0.75 - z) / 0.5
    
    # min(1, result) in xmm2
    movsd const_one(%rip), %xmm5
    comisd %xmm2, %xmm5
    jae .fmin2_ok
    movsd %xmm5, %xmm2
    
.fmin2_ok:
    # f = max(f, result) where f is in xmm4, result is in xmm2
    comisd %xmm4, %xmm2
    jb .fmax2_ok
    movsd %xmm2, %xmm4
    
.fmax2_ok:
    jmp .if_done
    
.if_else:
    # f = 1
    movsd const_one(%rip), %xmm4
    
.if_done:
    # m = min(m, f) where m is in xmm0, f is in xmm4
    comisd %xmm4, %xmm0
    jb .mmin_ok
    movsd %xmm4, %xmm0
    
.mmin_ok:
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
