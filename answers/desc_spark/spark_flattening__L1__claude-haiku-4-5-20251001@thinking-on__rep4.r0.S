.section .rodata
.align 8
const_one:      .double 1.0
const_zero:     .double 0.0
const_1e99:     .double 1e-99
const_0_85:     .double 0.85
const_0_75:     .double 0.75
const_0_1:      .double 0.1
const_0_5:      .double 0.5
sign_mask:      .double -0.0

.section .text
.globl spark_flattening

spark_flattening:
    # rdi = n
    # rsi = q (pressure/velocity/gamma data)
    # rdx = flat (output array)
    
    push rbp
    mov rbp, rsp
    sub rsp, 32
    
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    xor r8, r8          # i = 0
    
.loop_i:
    cmp r8, rdi
    jge .done
    
    # m = 1.0
    movsd const_one(%rip), %xmm0
    
    mov r9, -1          # j_offset = -1
    
.loop_j:
    cmp r9, 2
    jg .j_done
    
    mov r10, r8
    add r10, r9         # j = i + j_offset
    
    mov r11, r10
    add r11, 3
    imul r11, 7         # base = 7 * (j + 3)
    
    # d1 = |p[j+1] - p[j-1]|
    mov rax, r11
    add rax, 11         # offset to p[j+1]
    movsd (%rsi, %rax, 1), %xmm1
    
    mov rax, r11
    sub rax, 3          # offset to p[j-1]
    movsd (%rsi, %rax, 1), %xmm2
    
    subsd %xmm2, %xmm1
    
    # Absolute value of d1
    movsd sign_mask(%rip), %xmm2
    andpd %xmm2, %xmm1
    movsd %xmm1, [rbp - 16]  # Save d1 to stack
    
    # d2 = |p[j+2] - p[j-2]|
    mov rax, r11
    add rax, 18         # offset to p[j+2]
    movsd (%rsi, %rax, 1), %xmm3
    
    mov rax, r11
    sub rax, 10         # offset to p[j-2]
    movsd (%rsi, %rax, 1), %xmm4
    
    subsd %xmm4, %xmm3
    andpd %xmm2, %xmm3  # Absolute value
    
    # beta = d1 / max(d2, 1e-99)
    movsd const_1e99(%rip), %xmm4
    comisd %xmm4, %xmm3
    jae .beta_nomin
    movsd %xmm4, %xmm3
    
.beta_nomin:
    movsd [rbp - 16], %xmm1  # d1
    divsd %xmm3, %xmm1
    movsd %xmm1, [rbp - 24]  # Save beta
    
    # z = d1 / (gamma[j] * p[j])
    mov rax, r11
    add rax, 4          # offset to p[j]
    movsd (%rsi, %rax, 1), %xmm5
    
    mov rax, r11
    add rax, 5          # offset to gamma[j]
    movsd (%rsi, %rax, 1), %xmm6
    
    mulsd %xmm6, %xmm5  # gamma[j] * p[j]
    movsd [rbp - 16], %xmm1  # d1
    divsd %xmm5, %xmm1
    movsd %xmm1, [rbp - 8]   # Save z
    
    # f = max(0, min(1, (0.85 - beta) / 0.1))
    movsd const_0_85(%rip), %xmm4
    movsd [rbp - 24], %xmm5  # beta
    subsd %xmm5, %xmm4  # 0.85 - beta
    
    movsd const_0_1(%rip), %xmm5
    divsd %xmm5, %xmm4  # (0.85 - beta) / 0.1
    
    # min(1, result)
    movsd const_one(%rip), %xmm5
    comisd %xmm5, %xmm4
    jle .fmin1_ok
    movsd %xmm5, %xmm4
    
.fmin1_ok:
    # max(0, result)
    movsd const_zero(%rip), %xmm5
    comisd %xmm5, %xmm4
    jge .fmax0_ok
    movsd %xmm5, %xmm4
    
.fmax0_ok:
    # xmm4 = f
    
    # Check u[j+1] < u[j-1]
    mov rax, r11
    sub rax, 6          # offset to u[j-1]
    movsd (%rsi, %rax, 1), %xmm6
    
    mov rax, r11
    add rax, 8          # offset to u[j+1]
    movsd (%rsi, %rax, 1), %xmm7
    
    comisd %xmm6, %xmm7  # Compare u[j+1] with u[j-1]
    jae .if_else
    
    # u[j+1] < u[j-1]: f = max(f, min(1, (0.75 - z) / 0.5))
    movsd const_0_75(%rip), %xmm2
    movsd [rbp - 8], %xmm3   # z
    subsd %xmm3, %xmm2  # 0.75 - z
    
    movsd const_0_5(%rip), %xmm3
    divsd %xmm3, %xmm2  # (0.75 - z) / 0.5
    
    # min(1, result)
    comisd %xmm5, %xmm2
    jle .fmin1_ok2
    movsd %xmm5, %xmm2
    
.fmin1_ok2:
    # f = max(f, result)
    comisd %xmm2, %xmm4
    jge .fmax_ok
    movsd %xmm2, %xmm4
    
.fmax_ok:
    jmp .if_done
    
.if_else:
    # f = 1
    movsd const_one(%rip), %xmm4
    
.if_done:
    # m = min(m, f)
    comisd %xmm4, %xmm0
    jle .mmin_ok
    movsd %xmm4, %xmm0
    
.mmin_ok:
    inc r9
    jmp .loop_j
    
.j_done:
    # Store flat[i] = m
    movsd %xmm0, (%rdx, %r8, 8)
    
    inc r8
    jmp .loop_i
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    
    mov rsp, rbp
    pop rbp
    ret
