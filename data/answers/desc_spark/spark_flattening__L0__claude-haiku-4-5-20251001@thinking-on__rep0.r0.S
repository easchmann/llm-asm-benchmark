.globl spark_flattening
.text

spark_flattening:
    # Arguments:
    # rdi = n (number of cells)
    # rsi = q (primitive state array)
    # rdx = flat (output array)
    
    push rbx
    push r12
    push r13
    
    test rdi, rdi
    jle .L_done
    
    xor r12, r12            # i = 0
    
.L_loop_i:
    cmp r12, rdi
    jge .L_done
    
    movsd xmm10, [rip + const_1_0]      # m = 1.0
    
    mov r13, r12
    sub r13, 1              # ii = i - 1
    
.L_loop_ii:
    cmp r13, r12
    jg .L_after_inner
    
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    mov rax, r13
    add rax, 4
    imul rax, 7
    add rax, 4
    movsd xmm0, [rsi + rax*8]
    
    mov rax, r13
    add rax, 2
    imul rax, 7
    add rax, 4
    movsd xmm1, [rsi + rax*8]
    
    subsd xmm0, xmm1
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    mov rax, r13
    add rax, 5
    imul rax, 7
    add rax, 4
    movsd xmm2, [rsi + rax*8]
    
    mov rax, r13
    add rax, 1
    imul rax, 7
    add rax, 4
    movsd xmm3, [rsi + rax*8]
    
    subsd xmm2, xmm3
    
    # ad = abs(dp)
    movsd xmm4, xmm0
    xorpd xmm5, xmm5
    ucomisd xmm4, xmm5
    jae .L_ad_pos
    negsd xmm4
.L_ad_pos:
    
    # ad2 = abs(dp2)
    movsd xmm6, xmm2
    xorpd xmm5, xmm5
    ucomisd xmm6, xmm5
    jae .L_ad2_pos
    negsd xmm6
.L_ad2_pos:
    
    # beta = ad / max(ad2, 1e-99)
    movsd xmm7, [rip + const_1e_99]
    maxsd xmm6, xmm7
    movsd xmm8, xmm4
    divsd xmm8, xmm6
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    mov rax, r13
    add rax, 3
    imul rax, 7
    
    movsd xmm9, [rsi + rax*8 + 5*8]
    movsd xmm11, [rsi + rax*8 + 4*8]
    mulsd xmm9, xmm11
    
    movsd xmm5, xmm4
    divsd xmm5, xmm9
    
    # f = (0.85 - beta) / 0.1
    movsd xmm6, [rip + const_0_85]
    subsd xmm6, xmm8
    movsd xmm7, [rip + const_0_1]
    divsd xmm6, xmm7
    
    # Clamp f to [0, 1]
    xorpd xmm0, xmm0
    maxsd xmm6, xmm0
    movsd xmm3, [rip + const_1_0]
    minsd xmm6, xmm3
    
    # if Q(ii+1, VELX) < Q(ii-1, VELX)
    mov rax, r13
    add rax, 4
    imul rax, 7
    add rax, 1
    movsd xmm0, [rsi + rax*8]
    
    mov rax, r13
    add rax, 2
    imul rax, 7
    add rax, 1
    movsd xmm1, [rsi + rax*8]
    
    ucomisd xmm0, xmm1
    jae .L_else
    
    # if: fz = (0.75 - z) / 0.5
    movsd xmm7, [rip + const_0_75]
    subsd xmm7, xmm5
    movsd xmm8, [rip + const_0_5]
    divsd xmm7, xmm8
    
    # Clamp fz to [0, 1]
    xorpd xmm0, xmm0
    maxsd xmm7, xmm0
    movsd xmm3, [rip + const_1_0]
    minsd xmm7, xmm3
    
    # f = max(f, fz)
    maxsd xmm6, xmm7
    jmp .L_endif
    
.L_else:
    movsd xmm6, [rip + const_1_0]
    
.L_endif:
    # m = min(m, f)
    minsd xmm10, xmm6
    
    inc r13
    jmp .L_loop_ii
    
.L_after_inner:
    # flat[i] = m
    mov rax, r12
    imul rax, 8
    movsd [rdx + rax], xmm10
    
    inc r12
    jmp .L_loop_i
    
.L_done:
    pop r13
    pop r12
    pop rbx
    ret

.section .rodata
const_1_0: .double 1.0
const_0_85: .double 0.85
const_0_75: .double 0.75
const_0_5: .double 0.5
const_0_1: .double 0.1
const_1e_99: .double 1e-99
