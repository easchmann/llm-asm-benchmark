.text
.globl spark_flattening

spark_flattening:
    # rdi = n
    # rsi = q (pointer to primitive state)
    # rdx = flat (pointer to output)
    
    # Early exit if n <= 0
    test    %rdi, %rdi
    jle     .Lexit
    
    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Constants
    movsd   .LC0(%rip), %xmm0    # 1.0
    movsd   .LC1(%rip), %xmm1    # 1e-99
    movsd   .LC2(%rip), %xmm2    # 0.85
    movsd   .LC3(%rip), %xmm3    # 0.75
    movsd   .LC4(%rip), %xmm4    # 0.25
    
    xor     %r12, %r12           # i = 0
    
.Louter_loop:
    cmp     %r12, %rdi           # i < n
    jle     .Ldone
    
    # m = 1.0
    movsd   %xmm0, %xmm15        # xmm15 = m = 1.0
    
    # Inner loop: ii = i - 1; ii <= i + 1; ii++
    mov     %r12, %r13
    sub     $1, %r13             # ii = i - 1
    
.Linner_loop:
    cmp     $3, %r13
    jge     .Linner_end
    add     %r12, %r13
    cmp     $2, %r13
    jl      .Linner_end
    
    # Actually: ii starts at i-1 and goes to i+1
    mov     %r12, %r13
    sub     $1, %r13             # ii = i - 1
    
.Linner_start:
    mov     %r12, %r14
    add     $2, %r14             # r14 = i + 1
    cmp     %r14, %r13
    jg      .Linner_end
    
    # Calculate indices into q array
    # Q(ii+1, PRES) - pressure index: 7*(ii+1+3) + 4 = 7*ii + 49 + 4 = 7*ii + 53
    mov     %r13, %r8
    imul    $56, %r8             # 8 * 7 * ii
    mov     %r13, %r9
    imul    $7, %r9              # 7 * ii
    
    add     $56, %r8             # 7*ii + 56 = 7*(ii+8) but we need 7*(ii+3+1) + 4
    
    # Recalculate more carefully
    # Q(i, v) = q[7*(i+3) + v]
    # Q(ii+1, PRES) at index 7*(ii+1+3) + 4 = 7*ii + 28 + 4 = 7*ii + 32 (in units of double)
    # Q(ii-1, PRES) at index 7*(ii-1+3) + 4 = 7*ii - 7 + 28 + 4 = 7*ii + 25
    # Q(ii+2, PRES) at index 7*(ii+2+3) + 4 = 7*ii + 35 + 4 = 7*ii + 39
    # Q(ii-2, PRES) at index 7*(ii-2+3) + 4 = 7*ii - 14 + 28 + 4 = 7*ii + 18
    
    mov     %r13, %r8
    imul    $7, %r8              # 7*ii
    
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    movsd   32(%rsi,%r8,8), %xmm5  # Q(ii+1, PRES)
    movsd   25(%rsi,%r8,8), %xmm6  # Q(ii-1, PRES)
    subsd   %xmm6, %xmm5            # dp = xmm5
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    movsd   39(%rsi,%r8,8), %xmm7   # Q(ii+2, PRES)
    movsd   18(%rsi,%r8,8), %xmm8   # Q(ii-2, PRES)
    subsd   %xmm8, %xmm7            # dp2 = xmm7
    
    # ad = abs(dp)
    movsd   %xmm5, %xmm9
    andpd   .LC5(%rip), %xmm9        # abs(dp)
    
    # ad2 = abs(dp2)
    movsd   %xmm7, %xmm10
    andpd   .LC5(%rip), %xmm10       # abs(dp2)
    
    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movsd   %xmm10, %xmm11
    comisd  %xmm1, %xmm11
    jbe     .Luse_epsilon
    movsd   %xmm10, %xmm11
    jmp     .Ldivide_beta
.Luse_epsilon:
    movsd   %xmm1, %xmm11
.Ldivide_beta:
    divsd   %xmm11, %xmm9            # beta = xmm9
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    # Q(ii, GAMC) at index 7*(ii+3) + 5 = 7*ii + 26
    # Q(ii, PRES) at index 7*(ii+3) + 4 = 7*ii + 25
    movsd   26(%rsi,%r8,8), %xmm11   # Q(ii, GAMC)
    movsd   25(%rsi,%r8,8), %xmm12   # Q(ii, PRES)
    mulsd   %xmm12, %xmm11           # GAMC * PRES
    movsd   %xmm9, %xmm10            # save beta
    movsd   %xmm9, %xmm12            # ad is still in xmm9 but we saved it, use xmm9 for z calc
    divsd   %xmm11, %xmm9            # z = xmm9
    
    # f = (0.85 - beta) / (0.85 - 0.75)
    movsd   %xmm2, %xmm11
    subsd   %xmm10, %xmm11           # 0.85 - beta
    divsd   .LC6(%rip), %xmm11       # divide by 0.1
    movsd   %xmm11, %xmm12           # f = xmm12
    
    # f = min(f, 1.0)
    comisd  %xmm0, %xmm12
    jbe     .Lf_le_1
    movsd   %xmm0, %xmm12
.Lf_le_1:
    # f = max(f, 0.0)
    xorpd   %xmm11, %xmm11
    comisd  %xmm11, %xmm12
    jae     .Lf_ge_0
    movsd   %xmm11, %xmm12
.Lf_ge_0:
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    # Q(ii+1, VELX) at index 7*(ii+1+3) + 1 = 7*ii + 29
    # Q(ii-1, VELX) at index 7*(ii-1+3) + 1 = 7*ii + 22
    movsd   29(%rsi,%r8,8), %xmm11
    movsd   22(%rsi,%r8,8), %xmm13
    comisd  %xmm13, %xmm11
    jae     .Lelse_branch
    
    # Then branch: fz = (0.75 - z) / (0.75 - 0.25)
    movsd   %xmm3, %xmm14
    subsd   %xmm9, %xmm14           # 0.75 - z
    divsd   .LC7(%rip), %xmm14      # divide by 0.5
    
    # fz = min(fz, 1.0)
    comisd  %xmm0, %xmm14
    jbe     .Lfz_le_1
    movsd   %xmm0, %xmm14
.Lfz_le_1:
    # f = max(f, fz)
    comisd  %xmm14, %xmm12
    jae     .Lf_ge_fz
    movsd   %xmm14, %xmm12
.Lf_ge_fz:
    jmp     .Lupdate_m
    
.Lelse_branch:
    # Else: f = 1.0
    movsd   %xmm0, %xmm12
    
.Lupdate_m:
    # m = min(m, f)
    comisd  %xmm12, %xmm15
    jbe     .Lm_le_f
    movsd   %xmm12, %xmm15
.Lm_le_f:
    
    add     $1, %r13
    jmp     .Linner_start
    
.Linner_end:
    # Store flat[i] = m
    movsd   %xmm15, (%rdx,%r12,8)
    
    add     $1, %r12
    jmp     .Louter_loop
    
.Ldone:
    pop     %r15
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
.LC4: .double 0.25
.LC5: .quad 0x7fffffffffffffff  # Sign bit mask for abs
.LC6: .double 0.1              # 0.85 - 0.75
.LC7: .double 0.5              # 0.75 - 0.25
