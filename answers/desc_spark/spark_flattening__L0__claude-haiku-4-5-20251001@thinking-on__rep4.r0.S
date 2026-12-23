.globl spark_flattening
.text

spark_flattening:
    test rdi, rdi
    jle .exit
    
    xor r8, r8  # i = 0
    
.loop_i:
    cmp r8, rdi
    jge .exit
    
    # m = 1.0
    movsd xmm0, [rip + one]
    
    # ii loop: iterate from i-1 to i+1
    mov r9, r8
    sub r9, 1   # r9 = i - 1
    mov r11, r8
    add r11, 2  # r11 = i + 2
    
.loop_ii:
    cmp r9, r11
    jge .loop_ii_done
    
    # Compute dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    mov r10, r9
    add r10, 1
    imul r10, 56
    add r10, 200
    movsd xmm1, [rsi + r10]
    
    mov r10, r9
    sub r10, 1
    imul r10, 56
    add r10, 200
    movsd xmm2, [rsi + r10]
    
    subsd xmm1, xmm2
    movsd xmm9, xmm1
    
    # Compute dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    mov r10, r9
    add r10, 2
    imul r10, 56
    add r10, 200
    movsd xmm3, [rsi + r10]
    
    mov r10, r9
    sub r10, 2
    imul r10, 56
    add r10, 200
    movsd xmm4, [rsi + r10]
    
    subsd xmm3, xmm4
    movsd xmm10, xmm3
    
    # ad = abs(dp)
    movsd xmm5, xmm9
    xorpd xmm11, xmm11
    comisd xmm5, xmm11
    jge .ad_pos
    negsd xmm5
.ad_pos:
    movsd xmm9, xmm5
    
    # ad2 = abs(dp2)
    movsd xmm6, xmm10
    comisd xmm6, xmm11
    jge .ad2_pos
    negsd xmm6
.ad2_pos:
    movsd xmm10, xmm6
    
    # beta = ad / max(ad2, 1e-99)
    movsd xmm7, xmm10
    movsd xmm12, [rip + const_1e99]
    comisd xmm7, xmm12
    jge .use_ad2
    movsd xmm7, xmm12
.use_ad2:
    movsd xmm8, xmm9
    divsd xmm8, xmm7
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    mov r10, r9
    imul r10, 56
    add r10, 168
    movsd xmm3, [rsi + r10 + 40]
    movsd xmm4, [rsi + r10 + 32]
    mulsd xmm3, xmm4
    movsd xmm7, xmm9
    divsd xmm7, xmm3
    
    # f = (0.85 - beta) / 0.1
    movsd xmm5, [rip + const_085]
    subsd xmm5, xmm8
    movsd xmm6, [rip + const_01]
    divsd xmm5, xmm6
    
    # Clamp f to [0, 1]
    movsd xmm12, [rip + one]
    comisd xmm5, xmm12
    jbe .f_le_1
    movsd xmm5, xmm12
.f_le_1:
    xorpd xmm12, xmm12
    comisd xmm5, xmm12
    jae .f_ge_0
    movsd xmm5, xmm12
.f_ge_0:
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    mov r10, r9
    add r10, 1
    imul r10, 56
    add r10, 176
    movsd xmm1, [rsi + r10]
    
    mov r10, r9
    sub r10, 1
    imul r10, 56
    add r10, 176
    movsd xmm2, [rsi + r10]
    
    comisd xmm1, xmm2
    jae .else_branch
    
    # Then branch: compute fz
    movsd xmm3, [rip + const_075]
    subsd xmm3, xmm7
    movsd xmm4, [rip + const_05]
    divsd xmm3, xmm4
    
    # Clamp fz
    movsd xmm12, [rip + one]
    comisd xmm3, xmm12
    jbe .fz_le_1
    movsd xmm3, xmm12
.fz_le_1:
    xorpd xmm12, xmm12
    comisd xmm3, xmm12
    jae .fz_ge_0
    movsd xmm3, xmm12
.fz_ge_0:
    
    # f = max(f, fz)
    comisd xmm5, xmm3
    jae .f_ok
    movsd xmm5, xmm3
.f_ok:
    jmp .f_ready
    
.else_branch:
    movsd xmm5, [rip + one]
    
.f_ready:
    # m = min(m, f)
    comisd xmm0, xmm5
    jbe .m_ok
    movsd xmm0, xmm5
.m_ok:
    
    inc r9
    jmp .loop_ii
    
.loop_ii_done:
    movsd [rdx + r8*8], xmm0
    
    inc r8
    jmp .loop_i
    
.exit:
    ret

.section .rodata
one:         .double 1.0
const_085:   .double 0.85
const_01:    .double 0.1
const_075:   .double 0.75
const_05:    .double 0.5
const_1e99:  .double 1e-99
