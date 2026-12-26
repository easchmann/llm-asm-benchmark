.globl spark_flattening
.text

spark_flattening:
    testq %rdi, %rdi
    jle .exit
    
    xorq %r8, %r8  # i = 0
    
.loop_i:
    cmpq %rdi, %r8
    jge .exit
    
    # m = 1.0
    movsd one(%rip), %xmm0
    
    # ii loop: iterate from i-1 to i+1
    movq %r8, %r9
    subq $1, %r9   # r9 = i - 1
    movq %r8, %r11
    addq $2, %r11  # r11 = i + 2
    
.loop_ii:
    cmpq %r11, %r9
    jge .loop_ii_done
    
    # Compute dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    movq %r9, %r10
    addq $1, %r10
    imulq $56, %r10
    movsd 200(%rsi, %r10), %xmm1
    
    movq %r9, %r10
    subq $1, %r10
    imulq $56, %r10
    movsd 200(%rsi, %r10), %xmm2
    
    subsd %xmm2, %xmm1
    
    # Compute dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    movq %r9, %r10
    addq $2, %r10
    imulq $56, %r10
    movsd 200(%rsi, %r10), %xmm3
    
    movq %r9, %r10
    subq $2, %r10
    imulq $56, %r10
    movsd 200(%rsi, %r10), %xmm4
    
    subsd %xmm4, %xmm3
    
    # ad = abs(dp)
    movsd %xmm1, %xmm9
    xorpd %xmm11, %xmm11
    comisd %xmm11, %xmm9
    jge .ad_pos
    movsd sign_mask(%rip), %xmm12
    xorpd %xmm12, %xmm9
.ad_pos:
    
    # ad2 = abs(dp2)
    movsd %xmm3, %xmm10
    comisd %xmm11, %xmm10
    jge .ad2_pos
    movsd sign_mask(%rip), %xmm12
    xorpd %xmm12, %xmm10
.ad2_pos:
    
    # beta = ad / max(ad2, 1e-99)
    movsd %xmm10, %xmm7
    movsd const_1e99(%rip), %xmm12
    comisd %xmm12, %xmm7
    jge .use_ad2
    movsd %xmm12, %xmm7
.use_ad2:
    movsd %xmm9, %xmm8
    divsd %xmm7, %xmm8
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    movq %r9, %r10
    imulq $56, %r10
    movsd 208(%rsi, %r10), %xmm5
    movsd 200(%rsi, %r10), %xmm6
    mulsd %xmm6, %xmm5
    movsd %xmm9, %xmm7
    divsd %xmm5, %xmm7
    
    # f = (0.85 - beta) / 0.1
    movsd const_085(%rip), %xmm5
    subsd %xmm8, %xmm5
    movsd const_01(%rip), %xmm6
    divsd %xmm6, %xmm5
    
    # Clamp f to [0, 1]
    movsd one(%rip), %xmm12
    comisd %xmm12, %xmm5
    jbe .f_le_1
    movsd %xmm12, %xmm5
.f_le_1:
    xorpd %xmm12, %xmm12
    comisd %xmm12, %xmm5
    jae .f_ge_0
    movsd %xmm12, %xmm5
.f_ge_0:
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    movq %r9, %r10
    addq $1, %r10
    imulq $56, %r10
    movsd 176(%rsi, %r10), %xmm2
    
    movq %r9, %r10
    subq $1, %r10
    imulq $56, %r10
    movsd 176(%rsi, %r10), %xmm4
    
    comisd %xmm4, %xmm2
    jae .else_branch
    
    # Then branch: compute fz = (0.75 - z) / 0.5
    movsd const_075(%rip), %xmm3
    subsd %xmm7, %xmm3
    movsd const_05(%rip), %xmm6
    divsd %xmm6, %xmm3
    
    # Clamp fz to [0, 1]
    movsd one(%rip), %xmm12
    comisd %xmm12, %xmm3
    jbe .fz_le_1
    movsd %xmm12, %xmm3
.fz_le_1:
    xorpd %xmm12, %xmm12
    comisd %xmm12, %xmm3
    jae .fz_ge_0
    movsd %xmm12, %xmm3
.fz_ge_0:
    
    # f = max(f, fz)
    comisd %xmm3, %xmm5
    jae .f_ok
    movsd %xmm3, %xmm5
.f_ok:
    jmp .f_ready
    
.else_branch:
    movsd one(%rip), %xmm5
    
.f_ready:
    # m = min(m, f)
    comisd %xmm5, %xmm0
    jbe .m_ok
    movsd %xmm5, %xmm0
.m_ok:
    
    incq %r9
    jmp .loop_ii
    
.loop_ii_done:
    movsd %xmm0, (%rdx, %r8, 8)
    
    incq %r8
    jmp .loop_i
    
.exit:
    ret

.section .rodata
one:           .double 1.0
const_085:     .double 0.85
const_01:      .double 0.1
const_075:     .double 0.75
const_05:      .double 0.5
const_1e99:    .double 1e-99
sign_mask:     .double -0.0
