.globl spark_flattening
.text

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    push %r12
    push %r13
    
    test %rdi, %rdi
    jle .L_end
    
    xor %r12, %r12                  # i = 0

.L_i_loop:
    cmp %rdi, %r12
    jge .L_end                       # if i >= n, exit
    
    movsd const_1_0(%rip), %xmm10   # m = 1.0
    
    mov %r12, %r13
    sub $1, %r13                     # ii = i - 1
    
    mov %r12, %rax
    add $2, %rax                     # rax = i + 2

.L_ii_loop:
    cmp %rax, %r13                   # compare ii with i+2
    jge .L_ii_end                    # if ii >= i+2, exit (i.e., ii > i+1)
    
    # Compute dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    mov %r13, %rcx
    add $4, %rcx                     # rcx = ii + 4
    imul $7, %rcx                    # rcx = (ii + 4) * 7
    add $4, %rcx                     # rcx = (ii + 4) * 7 + 4
    movsd (%rsi, %rcx, 8), %xmm0    # xmm0 = Q(ii+1, PRES)
    
    mov %r13, %rcx
    add $2, %rcx                     # rcx = ii + 2
    imul $7, %rcx                    # rcx = (ii + 2) * 7
    add $4, %rcx                     # rcx = (ii + 2) * 7 + 4
    movsd (%rsi, %rcx, 8), %xmm1    # xmm1 = Q(ii-1, PRES)
    
    subsd %xmm1, %xmm0              # xmm0 = dp
    
    # Compute dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    mov %r13, %rcx
    add $5, %rcx                     # rcx = ii + 5
    imul $7, %rcx                    # rcx = (ii + 5) * 7
    add $4, %rcx                     # rcx = (ii + 5) * 7 + 4
    movsd (%rsi, %rcx, 8), %xmm2    # xmm2 = Q(ii+2, PRES)
    
    mov %r13, %rcx
    add $1, %rcx                     # rcx = ii + 1
    imul $7, %rcx                    # rcx = (ii + 1) * 7
    add $4, %rcx                     # rcx = (ii + 1) * 7 + 4
    movsd (%rsi, %rcx, 8), %xmm3    # xmm3 = Q(ii-2, PRES)
    
    subsd %xmm3, %xmm2              # xmm2 = dp2
    
    # Compute ad = |dp|
    movsd %xmm0, %xmm4
    xorpd %xmm5, %xmm5              # xmm5 = 0.0
    comisd %xmm5, %xmm4
    jae .L_ad_pos
    # dp < 0, negate it
    xorpd %xmm7, %xmm7
    subsd %xmm4, %xmm7
    movsd %xmm7, %xmm4
.L_ad_pos:
    
    # Compute ad2 = |dp2|
    movsd %xmm2, %xmm6
    xorpd %xmm5, %xmm5              # xmm5 = 0.0
    comisd %xmm5, %xmm6
    jae .L_ad2_pos
    # dp2 < 0, negate it
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7
    movsd %xmm7, %xmm6
.L_ad2_pos:
    
    # Compute beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movsd const_1e_99(%rip), %xmm7
    maxsd %xmm7, %xmm6              # xmm6 = max(ad2, 1e-99)
    movsd %xmm4, %xmm8
    divsd %xmm6, %xmm8              # xmm8 = beta
    
    # Compute z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    mov %r13, %rcx
    add $3, %rcx                     # rcx = ii + 3
    imul $7, %rcx                    # rcx = (ii + 3) * 7
    
    movsd 40(%rsi, %rcx, 8), %xmm9  # xmm9 = Q(ii, GAMC) [GAMC=5, 5*8=40]
    movsd 32(%rsi, %rcx, 8), %xmm11 # xmm11 = Q(ii, PRES) [PRES=4, 4*8=32]
    mulsd %xmm11, %xmm9             # xmm9 = Q(ii, GAMC) * Q(ii, PRES)
    
    movsd %xmm4, %xmm5
    divsd %xmm9, %xmm5              # xmm5 = z
    
    # Compute f = (0.85 - beta) / (0.85 - 0.75)
    movsd const_0_85(%rip), %xmm6
    subsd %xmm8, %xmm6              # xmm6 = 0.85 - beta
    movsd const_0_1(%rip), %xmm7
    divsd %xmm7, %xmm6              # xmm6 = f = (0.85 - beta) / 0.1
    
    # Clamp f to [0, 1]
    xorpd %xmm0, %xmm0              # xmm0 = 0.0
    maxsd %xmm0, %xmm6              # xmm6 = max(f, 0.0)
    movsd const_1_0(%rip), %xmm3
    minsd %xmm3, %xmm6              # xmm6 = min(f, 1.0)
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    mov %r13, %rcx
    add $4, %rcx                     # rcx = ii + 4
    imul $7, %rcx                    # rcx = (ii + 4) * 7
    add $1, %rcx                     # rcx = (ii + 4) * 7 + 1 [VELX=1]
    movsd (%rsi, %rcx, 8), %xmm0    # xmm0 = Q(ii+1, VELX)
    
    mov %r13, %rcx
    add $2, %rcx                     # rcx = ii + 2
    imul $7, %rcx                    # rcx = (ii + 2) * 7
    add $1, %rcx                     # rcx = (ii + 2) * 7 + 1 [VELX=1]
    movsd (%rsi, %rcx, 8), %xmm1    # xmm1 = Q(ii-1, VELX)
    
    comisd %xmm1, %xmm0
    jae .L_else
    
    # Q(ii+1, VELX) < Q(ii-1, VELX)
    # Compute fz = (0.75 - z) / (0.75 - 0.25)
    movsd const_0_75(%rip), %xmm7
    subsd %xmm5, %xmm7              # xmm7 = 0.75 - z
    movsd const_0_5(%rip), %xmm8
    divsd %xmm8, %xmm7              # xmm7 = fz = (0.75 - z) / 0.5
    
    # Clamp fz to [0, 1]
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm7              # xmm7 = max(fz, 0.0)
    movsd const_1_0(%rip), %xmm3
    minsd %xmm3, %xmm7              # xmm7 = min(fz, 1.0)
    
    # f = max(f, fz)
    maxsd %xmm7, %xmm6
    jmp .L_endif
    
.L_else:
    # f = 1.0
    movsd const_1_0(%rip), %xmm6
    
.L_endif:
    # m = min(m, f)
    minsd %xmm6, %xmm10
    
    inc %r13
    jmp .L_ii_loop
    
.L_ii_end:
    # Store flat[i] = m
    mov %r12, %rax
    imul $8, %rax
    movsd %xmm10, (%rdx, %rax, 1)
    
    inc %r12
    jmp .L_i_loop
    
.L_end:
    pop %r13
    pop %r12
    ret

.section .rodata
const_1_0: .double 1.0
const_0_85: .double 0.85
const_0_75: .double 0.75
const_0_5: .double 0.5
const_0_1: .double 0.1
const_1e_99: .double 1e-99
