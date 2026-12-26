.section .rodata
.align 16
const_1_0:      .double 1.0
const_0_85:     .double 0.85
const_0_75:     .double 0.75
const_0_10:     .double 0.10
const_0_50:     .double 0.50
const_0_25:     .double 0.25
const_1e99:     .double 1e-99
const_0:        .double 0.0

# 128-bit mask for absolute value (clears sign bit)
abs_mask:       .quad 0x7FFFFFFFFFFFFFFF
                .quad 0x7FFFFFFFFFFFFFFF

.text
.globl spark_flattening

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    test %rdi, %rdi
    jle .Lreturn
    
    xor %r8, %r8            # i = 0
    
.Louter_loop:
    cmp %r8, %rdi
    jge .Lreturn
    
    movsd const_1_0(%rip), %xmm0    # m = 1.0
    
    mov %r8, %r9
    sub $1, %r9             # ii = i - 1
    
.Linner_loop:
    mov %r8, %r10
    add $2, %r10            # check if ii > i + 1
    cmp %r9, %r10
    jle .Linner_done
    
    # Compute dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    # Q(ii+1, PRES) = q[7*(ii+1+3) + 4] = q[7*(ii+4) + 4]
    mov %r9, %r10
    add $4, %r10
    imul $56, %r10          # 56 = 7*8
    add $32, %r10           # 32 = 4*8 (PRES offset)
    movsd (%rsi, %r10), %xmm1   # Q(ii+1, PRES)
    
    # Q(ii-1, PRES) = q[7*(ii-1+3) + 4] = q[7*(ii+2) + 4]
    mov %r9, %r10
    add $2, %r10
    imul $56, %r10
    add $32, %r10
    movsd (%rsi, %r10), %xmm2   # Q(ii-1, PRES)
    
    subsd %xmm2, %xmm1         # xmm1 = dp
    
    # Compute dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    # Q(ii+2, PRES) = q[7*(ii+5) + 4]
    mov %r9, %r10
    add $5, %r10
    imul $56, %r10
    add $32, %r10
    movsd (%rsi, %r10), %xmm3   # Q(ii+2, PRES)
    
    # Q(ii-2, PRES) = q[7*(ii+1) + 4]
    mov %r9, %r10
    add $1, %r10
    imul $56, %r10
    add $32, %r10
    movsd (%rsi, %r10), %xmm2   # Q(ii-2, PRES)
    
    subsd %xmm2, %xmm3         # xmm3 = dp2
    
    # Compute ad = |dp| and ad2 = |dp2|
    movsd %xmm1, %xmm4
    andpd abs_mask(%rip), %xmm4 # xmm4 = ad
    
    movsd %xmm3, %xmm5
    andpd abs_mask(%rip), %xmm5 # xmm5 = ad2
    
    # Compute beta = ad / max(ad2, 1e-99)
    movsd %xmm5, %xmm6
    movsd const_1e99(%rip), %xmm2
    maxsd %xmm2, %xmm6         # xmm6 = max(ad2, 1e-99)
    movsd %xmm4, %xmm7
    divsd %xmm6, %xmm7         # xmm7 = beta
    
    # Compute z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    # Q(ii, GAMC) = q[7*(ii+3) + 5]
    # Q(ii, PRES) = q[7*(ii+3) + 4]
    mov %r9, %r10
    add $3, %r10
    imul $56, %r10             # r10 = base offset for cell ii
    
    mov %r10, %r11
    add $40, %r11              # 40 = 5*8 (GAMC offset)
    movsd (%rsi, %r11), %xmm2  # Q(ii, GAMC)
    
    mov %r10, %r11
    add $32, %r11              # 32 = 4*8 (PRES offset)
    movsd (%rsi, %r11), %xmm3  # Q(ii, PRES)
    
    mulsd %xmm3, %xmm2         # xmm2 = GAMC * PRES
    movsd %xmm4, %xmm6
    divsd %xmm2, %xmm6         # xmm6 = z
    
    # Compute f = clamp((0.85 - beta) / 0.10, 0, 1)
    movsd const_0_85(%rip), %xmm2
    subsd %xmm7, %xmm2
    movsd const_0_10(%rip), %xmm3
    divsd %xmm3, %xmm2         # xmm2 = (0.85 - beta) / 0.10
    
    movsd const_0(%rip), %xmm3
    maxsd %xmm3, %xmm2         # max with 0
    movsd const_1_0(%rip), %xmm3
    minsd %xmm3, %xmm2         # min with 1.0, xmm2 = f
    
    # Check velocity: if Q(ii+1, VELX) < Q(ii-1, VELX)
    # Q(ii+1, VELX) = q[7*(ii+4) + 1]
    mov %r9, %r10
    add $4, %r10
    imul $56, %r10
    add $8, %r10               # 8 = 1*8 (VELX offset)
    movsd (%rsi, %r10), %xmm3  # Q(ii+1, VELX)
    
    # Q(ii-1, VELX) = q[7*(ii+2) + 1]
    mov %r9, %r10
    add $2, %r10
    imul $56, %r10
    add $8, %r10
    movsd (%rsi, %r10), %xmm4  # Q(ii-1, VELX)
    
    comisd %xmm4, %xmm3        # compare xmm3 < xmm4
    jge .Lno_compress          # if not (xmm3 < xmm4), jump
    
    # Then: compute fz = clamp((0.75 - z) / 0.50, 0, 1)
    movsd const_0_75(%rip), %xmm3
    subsd %xmm6, %xmm3         # xmm3 = 0.75 - z
    movsd const_0_50(%rip), %xmm4
    divsd %xmm4, %xmm3         # xmm3 = (0.75 - z) / 0.50
    
    movsd const_0(%rip), %xmm4
    maxsd %xmm4, %xmm3         # max with 0
    movsd const_1_0(%rip), %xmm4
    minsd %xmm4, %xmm3         # min with 1.0, xmm3 = fz
    
    # f = max(f, fz)
    maxsd %xmm3, %xmm2
    
    jmp .Lafter_vel_check
    
.Lno_compress:
    movsd const_1_0(%rip), %xmm2
    
.Lafter_vel_check:
    # m = min(m, f)
    minsd %xmm2, %xmm0
    
    add $1, %r9
    jmp .Linner_loop
    
.Linner_done:
    movsd %xmm0, (%rdx, %r8, 8)
    
    add $1, %r8
    jmp .Louter_loop
    
.Lreturn:
    ret
