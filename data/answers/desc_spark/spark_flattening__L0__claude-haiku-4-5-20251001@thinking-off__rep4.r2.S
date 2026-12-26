.text
.globl spark_flattening

spark_flattening:
    # rdi = n
    # rsi = q (pointer to primitive state)
    # rdx = flat (pointer to output)
    
    test    %rdi, %rdi
    jle     .Lexit
    
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    
    xor     %r12, %r12           # i = 0
    
.Louter_loop:
    cmp     %r12, %rdi
    jge     .Ldone
    
    # m = 1.0
    movsd   .LC0(%rip), %xmm15   # xmm15 = m = 1.0
    
    # Inner loop: ii from i-1 to i+1
    mov     %r12, %r13
    sub     $1, %r13             # ii = i - 1
    
.Linner_start:
    mov     %r12, %r14
    add     $2, %r14             # i + 1
    cmp     %r14, %r13
    jg      .Linner_end
    
    # Calculate base index for cell ii: 7*(ii+3)
    mov     %r13, %r8
    add     $3, %r8              # ii + 3
    imul    $7, %r8              # 7*(ii+3), r8 is base offset in doubles
    
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    mov     %r8, %r9
    add     $11, %r9             # 7*(ii+3) + 7 + 4
    mov     %r8, %r10
    add     $3, %r10             # 7*(ii+3) - 7 + 4 = 7*(ii+3) - 3
    
    movsd   (%rsi,%r9,8), %xmm5  # Q(ii+1, PRES)
    movsd   (%rsi,%r10,8), %xmm6 # Q(ii-1, PRES)
    subsd   %xmm6, %xmm5         # dp = xmm5
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    mov     %r8, %r9
    add     $18, %r9             # 7*(ii+3) + 14 + 4
    mov     %r8, %r10
    sub     $10, %r10            # 7*(ii+3) - 14 + 4
    
    movsd   (%rsi,%r9,8), %xmm7  # Q(ii+2, PRES)
    movsd   (%rsi,%r10,8), %xmm8 # Q(ii-2, PRES)
    subsd   %xmm8, %xmm7         # dp2 = xmm7
    
    # ad = abs(dp)
    movsd   %xmm5, %xmm9
    andpd   .LC5(%rip), %xmm9    # ad = |dp|
    
    # ad2 = abs(dp2)
    movsd   %xmm7, %xmm10
    andpd   .LC5(%rip), %xmm10   # ad2 = |dp2|
    
    # beta = ad / max(ad2, 1e-99)
    movsd   .LC1(%rip), %xmm11
    maxsd   %xmm11, %xmm10       # xmm10 = max(ad2, 1e-99)
    movsd   %xmm9, %xmm11
    divsd   %xmm10, %xmm11       # beta = xmm11
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    mov     %r8, %r9
    add     $5, %r9              # 7*(ii+3) + 5 = index for Q(ii, GAMC)
    mov     %r8, %r10
    add     $4, %r10             # 7*(ii+3) + 4 = index for Q(ii, PRES)
    
    movsd   (%rsi,%r9,8), %xmm12 # Q(ii, GAMC)
    movsd   (%rsi,%r10,8), %xmm13# Q(ii, PRES)
    mulsd   %xmm13, %xmm12       # GAMC * PRES
    
    movsd   %xmm9, %xmm14
    divsd   %xmm12, %xmm14       # z = xmm14
    
    # f = (0.85 - beta) / 0.1
    movsd   .LC2(%rip), %xmm12   # 0.85
    subsd   %xmm11, %xmm12       # 0.85 - beta
    divsd   .LC6(%rip), %xmm12   # divide by 0.1, f = xmm12
    
    # f = clamp(f, 0.0, 1.0)
    movsd   .LC0(%rip), %xmm13   # 1.0
    minsd   %xmm13, %xmm12       # min(f, 1.0)
    xorpd   %xmm13, %xmm13       # 0.0
    maxsd   %xmm13, %xmm12       # max(f, 0.0)
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    mov     %r8, %r9
    add     $8, %r9              # 7*(ii+3) + 7 + 1
    mov     %r8, %r10
    sub     $6, %r10             # 7*(ii+3) - 7 + 1
    
    movsd   (%rsi,%r9,8), %xmm11
    movsd   (%rsi,%r10,8), %xmm13
    comisd  %xmm13, %xmm11
    jae     .Lelse_branch
    
    # Then branch: fz = (0.75 - z) / 0.5
    movsd   .LC3(%rip), %xmm11   # 0.75
    subsd   %xmm14, %xmm11       # 0.75 - z
    divsd   .LC7(%rip), %xmm11   # divide by 0.5, fz = xmm11
    
    # fz = clamp(fz, 0.0, 1.0)
    movsd   .LC0(%rip), %xmm13   # 1.0
    minsd   %xmm13, %xmm11       # min(fz, 1.0)
    xorpd   %xmm13, %xmm13       # 0.0
    maxsd   %xmm13, %xmm11       # max(fz, 0.0)
    
    # f = max(f, fz)
    maxsd   %xmm11, %xmm12
    jmp     .Lupdate_m
    
.Lelse_branch:
    movsd   .LC0(%rip), %xmm12   # f = 1.0
    
.Lupdate_m:
    # m = min(m, f)
    minsd   %xmm12, %xmm15
    
    add     $1, %r13
    jmp     .Linner_start
    
.Linner_end:
    movsd   %xmm15, (%rdx,%r12,8)
    add     $1, %r12
    jmp     .Louter_loop
    
.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
.Lexit:
    ret

.section .rodata
.LC0: .double 1.0
.LC1: .double 1e-99
.LC2: .double 0.85
.LC3: .double 0.75
.LC6: .double 0.1
.LC7: .double 0.5
.LC5: .quad 0x7fffffffffffffff
