.section .rodata
.align 8
const_1_0:      .double 1.0
const_0_85:     .double 0.85
const_0_75:     .double 0.75
const_0_10:     .double 0.10
const_0_50:     .double 0.50
const_1e99:     .double 1e-99
abs_mask:       .quad 0x7FFFFFFFFFFFFFFF

.text
.globl spark_flattening

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    
    test %rdi, %rdi
    jle .Lreturn
    
    xor %rax, %rax          # i = 0
    
.Louter_loop:
    cmp %rax, %rdi
    jge .Lreturn
    
    movsd const_1_0(%rip), %xmm0    # m = 1.0
    
    mov $0, %r9             # inner loop counter
    
.Linner_loop:
    cmp $3, %r9
    jge .Linner_done
    
    # ii = i + counter - 1
    mov %rax, %r8
    add %r9, %r8
    sub $1, %r8
    
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    mov %r8, %r10
    add $4, %r10            # ii+1+3
    imul $56, %r10          # 56*(ii+4)
    add $32, %r10           # PRES offset
    movsd (%rsi, %r10), %xmm1
    
    mov %r8, %r10
    add $2, %r10            # ii-1+3
    imul $56, %r10
    add $32, %r10
    movsd (%rsi, %r10), %xmm2
    
    subsd %xmm2, %xmm1      # xmm1 = dp
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    mov %r8, %r10
    add $5, %r10            # ii+2+3
    imul $56, %r10
    add $32, %r10
    movsd (%rsi, %r10), %xmm3
    
    mov %r8, %r10
    add $1, %r10            # ii-2+3
    imul $56, %r10
    add $32, %r10
    movsd (%rsi, %r10), %xmm6
    
    subsd %xmm6, %xmm3      # xmm3 = dp2
    
    # ad = |dp|
    movsd %xmm1, %xmm5
    andpd abs_mask(%rip), %xmm5
    
    # ad2 = |dp2|
    movsd %xmm3, %xmm6
    andpd abs_mask(%rip), %xmm6
    
    # beta = ad / max(ad2, 1e-99)
    movsd %xmm6, %xmm7
    movsd const_1e99(%rip), %xmm2
    maxsd %xmm2, %xmm7
    movsd %xmm5, %xmm4
    divsd %xmm7, %xmm4      # xmm4 = beta
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    mov %r8, %r10
    add $3, %r10
    imul $56, %r10
    
    mov %r10, %r11
    add $40, %r11           # GAMC offset (5*8)
    movsd (%rsi, %r11), %xmm3
    
    mov %r10, %r11
    add $32, %r11           # PRES offset
    movsd (%rsi, %r11), %xmm2
    
    mulsd %xmm2, %xmm3     # xmm3 = GAMC * PRES
    
    movsd %xmm5, %xmm7
    divsd %xmm3, %xmm7     # xmm7 = z
    
    # f = clamp((0.85 - beta) / 0.10, 0, 1)
    movsd const_0_85(%rip), %xmm2
    subsd %xmm4, %xmm2
    movsd const_0_10(%rip), %xmm3
    divsd %xmm3, %xmm2
    
    xorpd %xmm3, %xmm3
    movsd const_1_0(%rip), %xmm1
    maxsd %xmm3, %xmm2
    minsd %xmm1, %xmm2      # xmm2 = f
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    mov %r8, %r10
    add $4, %r10
    imul $56, %r10
    add $8, %r10            # VELX offset
    movsd (%rsi, %r10), %xmm3
    
    mov %r8, %r10
    add $2, %r10
    imul $56, %r10
    add $8, %r10
    movsd (%rsi, %r10), %xmm5
    
    comisd %xmm5, %xmm3
    jge .Lno_compress
    
    # Then branch: fz = clamp((0.75 - z) / 0.50, 0, 1)
    movsd const_0_75(%rip), %xmm3
    subsd %xmm7, %xmm3
    movsd const_0_50(%rip), %xmm1
    divsd %xmm1, %xmm3
    
    xorpd %xmm1, %xmm1
    movsd const_1_0(%rip), %xmm6
    maxsd %xmm1, %xmm3
    minsd %xmm6, %xmm3
    
    maxsd %xmm3, %xmm2      # f = max(f, fz)
    
    jmp .Lafter_vel_check
    
.Lno_compress:
    movsd const_1_0(%rip), %xmm2
    
.Lafter_vel_check:
    # m = min(m, f)
    minsd %xmm2, %xmm0
    
    add $1, %r9
    jmp .Linner_loop
    
.Linner_done:
    movsd %xmm0, (%rdx, %rax, 8)
    
    add $1, %rax
    jmp .Louter_loop
    
.Lreturn:
    ret
