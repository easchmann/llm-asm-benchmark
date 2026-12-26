.section .data
const_0: .double 0.0
const_1: .double 1.0
const_0_85: .double 0.85
const_0_75: .double 0.75
const_0_25: .double 0.25
const_1e_minus_99: .double 1e-99

.section .text
.globl spark_flattening

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    push rbp
    mov rbp, rsp
    push r12
    push r13
    sub rsp, 16
    
    xor r8, r8  # i = 0
    
.Lcell_loop_i:
    cmp r8, rdi
    jge .Lcell_loop_i_end
    
    # Initialize minimum to 1.0
    movsd xmm0, [rip + const_1]
    
    # Loop j_offset = -1, 0, 1
    mov r9, -1
    
.Lcell_loop_j:
    cmp r9, 2
    jge .Lcell_loop_j_end
    
    # j = i + j_offset
    mov r10, r8
    add r10, r9
    
    # pressure[j-1]: cell (j-1) at offset (j+2) in array
    mov r11, r10
    add r11, 2
    mov r12, r11
    imul r12, 56
    movsd xmm1, [rsi + r12 + 32]
    
    # pressure[j+1]: cell (j+1) at offset (j+4) in array
    mov r11, r10
    add r11, 4
    mov r13, r11
    imul r13, 56
    movsd xmm2, [rsi + r13 + 32]
    
    # d = |pressure[j+1] - pressure[j-1]|
    subsd xmm2, xmm1
    movsd xmm3, xmm2
    xorpd xmm4, xmm4
    cmpltsd xmm4, xmm3
    movq rax, xmm4
    test rax, rax
    jz .Ld_pos
    xorpd xmm3, xmm3
    subsd xmm3, xmm2
    movsd xmm2, xmm3
.Ld_pos:
    # xmm2 = |d|
    
    # pressure[j-2]: cell (j-2) at offset (j+1) in array
    mov r11, r10
    add r11, 1
    mov r12, r11
    imul r12, 56
    movsd xmm3, [rsi + r12 + 32]
    
    # pressure[j+2]: cell (j+2) at offset (j+5) in array
    mov r11, r10
    add r11, 5
    mov r13, r11
    imul r13, 56
    movsd xmm4, [rsi + r13 + 32]
    
    # denominator = |pressure[j+2] - pressure[j-2]|
    subsd xmm4, xmm3
    movsd xmm5, xmm4
    xorpd xmm6, xmm6
    cmpltsd xmm6, xmm5
    movq rax, xmm6
    test rax, rax
    jz .Ldenom_pos
    xorpd xmm5, xmm5
    subsd xmm5, xmm4
    movsd xmm4, xmm5
.Ldenom_pos:
    # denominator = max(|pressure[j+2] - pressure[j-2]|, 1e-99)
    movsd xmm5, [rip + const_1e_minus_99]
    maxsd xmm4, xmm5
    
    # beta = d / denominator
    movsd xmm5, xmm2
    divsd xmx5, xmm4
    
    # Get gamma[j] and pressure[j]: cell j at offset (j+3)
    mov r11, r10
    add r11, 3
    mov r12, r11
    imul r12, 56
    
    movsd xmm6, [rsi + r12 + 40]  # gamma[j]
    movsd xmm7, [rsi + r12 + 32]  # pressure[j]
    
    # z = d / (gamma[j] * pressure[j])
    movsd xmm8, xmm6
    mulsd xmm8, xmm7
    movsd xmm9, xmm2
    divsd xmm9, xmm8
    
    # vx[j-1]
    mov r11, r10
    add r11, 2
    mov r12, r11
    imul r12, 56
    movsd xmm10, [rsi + r12 + 8]
    
    # vx[j+1]
    mov r11, r10
    add r11, 4
    mov r13, r11
    imul r13, 56
    movsd xmm11, [rsi + r13 + 8]
    
    # Check if vx[j+1] < vx[j-1]
    cmpltsd xmm11, xmm10
    movq rax, xmm11
    test rax, rax
    jz .Lno_vel_dec
    
    # Velocity decreasing: compute max of two parts
    # Part 1: (0.85 - beta) / 0.1, clamped to [0, 1]
    movsd xmm12, [rip + const_0_85]
    subsd xmm12, xmm5
    movsd xmm13, [rip + const_0_85]
    subsd xmm13, [rip + const_0_75]
    divsd xmm12, xmm13
    
    xorpd xmm13, xmm13
    maxsd xmm12, xmm13
    movsd xmm13, [rip + const_1]
    minsd xmm12, xmm13
    
    # Part 2: (0.75 - z) / 0.5, capped at 1
    movsd xmm13, [rip + const_0_75]
    subsd xmm13, xmm9
    movsd xmm14, [rip + const_0_75]
    subsd xmm14, [rip + const_0_25]
    divsd xmm13, xmm14
    
    movsd xmm14, [rip + const_1]
    minsd xmm13, xmm14
    
    # value = max(part1, part2)
    maxsd xmm12, xmm13
    movsd xmm15, xmm12
    jmp .Lval_done
    
.Lno_vel_dec:
    movsd xmm15, [rip + const_1]
    
.Lval_done:
    minsd xmm0, xmm15
    
    inc r9
    jmp .Lcell_loop_j
    
.Lcell_loop_j_end:
    movsd [rdx + r8*8], xmm0
    
    inc r8
    jmp .Lcell_loop_i
    
.Lcell_loop_i_end:
    add rsp, 16
    pop r13
    pop r12
    pop rbp
    ret
