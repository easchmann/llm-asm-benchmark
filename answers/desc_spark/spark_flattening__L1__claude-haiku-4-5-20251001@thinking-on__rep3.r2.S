.globl spark_flattening
.text

spark_flattening:
    test %rdi, %rdi
    jle .end
    
    xor %r8, %r8        # i = 0

.loop_i:
    cmp %r8, %rdi
    jge .end
    
    movsd .const_one(%rip), %xmm0    # m = 1.0
    
    mov $-1, %r9                     # j_offset = -1

.loop_j:
    cmp $2, %r9
    jge .done_j
    
    mov %r8, %r10
    add %r9, %r10               # j = i + j_offset
    
    # Load p[j-1] from q[7*(j+2)+4]
    mov %r10, %r11
    add $2, %r11
    imul $56, %r11              # 7 * 8 = 56 bytes per cell
    movsd 32(%rsi, %r11), %xmm1 # pressure at offset 4*8 = 32
    
    # Load p[j+1] from q[7*(j+4)+4]
    mov %r10, %r11
    add $4, %r11
    imul $56, %r11
    movsd 32(%rsi, %r11), %xmm2
    
    # d1 = |p[j+1] - p[j-1]|
    subsd %xmm1, %xmm2
    movsd %xmm2, %xmm3
    xorpd %xmm1, %xmm1
    subsd %xmm3, %xmm1
    maxsd %xmm1, %xmm2
    
    # Load p[j-2] from q[7*(j+1)+4]
    mov %r10, %r11
    add $1, %r11
    imul $56, %r11
    movsd 32(%rsi, %r11), %xmm3
    
    # Load p[j+2] from q[7*(j+5)+4]
    mov %r10, %r11
    add $5, %r11
    imul $56, %r11
    movsd 32(%rsi, %r11), %xmm4
    
    # d2 = |p[j+2] - p[j-2]|
    subsd %xmm3, %xmm4
    movsd %xmm4, %xmm5
    xorpd %xmm3, %xmm3
    subsd %xmm5, %xmm3
    maxsd %xmm3, %xmm4
    
    # beta = d1 / max(d2, 1e-99)
    maxsd .const_eps(%rip), %xmm4
    movsd %xmm2, %xmm5
    divsd %xmm4, %xmm5
    
    # Load p[j] and gamma[j] from q[7*(j+3)+...]
    mov %r10, %r11
    add $3, %r11
    imul $56, %r11
    movsd 32(%rsi, %r11), %xmm3 # p[j]
    movsd 40(%rsi, %r11), %xmm6 # gamma[j] at offset 5*8 = 40
    
    # z = d1 / (gamma[j] * p[j])
    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm2, %xmm4
    divsd %xmm7, %xmm4
    
    # f = max(0, min(1, (0.85 - beta) / 0.1))
    movsd .const_p85(%rip), %xmm7
    subsd %xmm5, %xmm7
    divsd .const_p1(%rip), %xmm7
    minsd .const_one(%rip), %xmm7
    maxsd .const_zero(%rip), %xmm7
    
    # Load u[j-1] and u[j+1]
    mov %r10, %r11
    add $2, %r11
    imul $56, %r11
    movsd 8(%rsi, %r11), %xmm8
    
    mov %r10, %r11
    add $4, %r11
    imul $56, %r11
    movsd 8(%rsi, %r11), %xmm9
    
    # if u[j+1] < u[j-1]
    ucomisd %xmm8, %xmm9
    jae .else_branch
    
    # Then: f = max(f, min(1, (0.75 - z) / 0.5))
    movsd .const_p75(%rip), %xmm1
    subsd %xmm4, %xmm1
    divsd .const_p5(%rip), %xmm1
    minsd .const_one(%rip), %xmm1
    maxsd %xmm7, %xmm1
    movsd %xmm1, %xmm7
    
    jmp .f_computed
    
.else_branch:
    movsd .const_one(%rip), %xmm7
    
.f_computed:
    # m = min(m, f)
    minsd %xmm7, %xmm0
    
    # Next j_offset
    add $1, %r9
    jmp .loop_j
    
.done_j:
    movsd %xmm0, (%rdx, %r8, 8)
    
    add $1, %r8
    jmp .loop_i
    
.end:
    ret

.data
.align 8
.const_zero:
    .double 0.0
.const_one:
    .double 1.0
.const_eps:
    .double 1e-99
.const_p85:
    .double 0.85
.const_p75:
    .double 0.75
.const_p5:
    .double 0.5
.const_p1:
    .double 0.1
