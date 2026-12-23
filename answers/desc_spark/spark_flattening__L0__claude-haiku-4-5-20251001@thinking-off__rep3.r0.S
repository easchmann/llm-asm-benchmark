.globl spark_flattening
.section .text
.align 16

spark_flattening:
    # Arguments:
    # rdi = n
    # rsi = q (pointer to doubles)
    # rdx = flat (pointer to doubles)
    
    # Guard cells are at indices -3, -2, -1, 0, 1, 2, ..., n-1, n, n+1, n+2
    # For cell i (0 <= i < n), we access cells i-1, i, i+1 in the inner loop
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    
    # rdi = n (already in place)
    # rsi = q
    # rdx = flat
    
    test rdi, rdi
    jle .exit
    
    xor r8, r8              # i = 0
    
.loop_i:
    cmp r8, rdi
    jge .done_i
    
    # m = 1.0
    movsd xmm0, [.one]      # xmm0 = 1.0 (m)
    
    # Inner loop: ii from i-1 to i+1
    mov r9, r8
    sub r9, 1               # r9 = ii start (i - 1)
    
.loop_ii:
    cmp r9, r8
    jg .done_ii
    
    # Calculate indices for Q macro: Q(i, v) = q[7 * (i + 3) + v]
    
    # Load Q(ii + 1, PRES) - Q(ii - 1, PRES)
    mov rax, r9
    add rax, 1
    add rax, 3              # ii + 1 + 3
    mov rcx, 7
    imul rax, rcx
    add rax, 4              # PRES = 4
    movsd xmm1, [rsi + rax * 8]   # Q(ii + 1, PRES)
    
    mov rax, r9
    sub rax, 1
    add rax, 3              # ii - 1 + 3
    imul rax, rcx
    add rax, 4
    movsd xmm2, [rsi + rax * 8]   # Q(ii - 1, PRES)
    
    subsd xmm1, xmm2        # dp = Q(ii + 1, PRES) - Q(ii - 1, PRES)
    
    # Load Q(ii + 2, PRES) - Q(ii - 2, PRES)
    mov rax, r9
    add rax, 2
    add rax, 3              # ii + 2 + 3
    imul rax, rcx
    add rax, 4
    movsd xmm3, [rsi + rax * 8]   # Q(ii + 2, PRES)
    
    mov rax, r9
    sub rax, 2
    add rax, 3              # ii - 2 + 3
    imul rax, rcx
    add rax, 4
    movsd xmm4, [rsi + rax * 8]   # Q(ii - 2, PRES)
    
    subsd xmm3, xmm4        # dp2 = Q(ii + 2, PRES) - Q(ii - 2, PRES)
    
    # ad = |dp|
    movsd xmm5, xmm1
    xorpd xmm6, xmm6
    comisd xmm5, xmm6
    jbe .abs_dp_neg
    movsd xmm5, xmm1
    jmp .abs_dp_done
.abs_dp_neg:
    negsd xmm5, xmm1
.abs_dp_done:
    
    # ad2 = |dp2|
    movsd xmm7, xmm3
    comisd xmm7, xmm6
    jbe .abs_dp2_neg
    movsd xmm7, xmm3
    jmp .abs_dp2_done
.abs_dp2_neg:
    negsd xmm7, xmm3
.abs_dp2_done:
    
    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movsd xmm8, [.epsilon]  # 1e-99
    comisd xmm7, xmm8
    ja .beta_use_ad2
    movsd xmm7, xmm8
.beta_use_ad2:
    movsd xmm9, xmm5
    divsd xmm9, xmm7        # beta = ad / ad2
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    mov rax, r9
    add rax, 3              # ii + 3
    imul rax, rcx
    
    mov r10, rax
    add r10, 5              # GAMC = 5
    movsd xmm10, [rsi + r10 * 8]   # Q(ii, GAMC)
    
    mov r11, rax
    add r11, 4              # PRES = 4
    movsd xmm11, [rsi + r11 * 8]   # Q(ii, PRES)
    
    mulsd xmm10, xmm11      # Q(ii, GAMC) * Q(ii, PRES)
    movsd xmm12, xmm5
    divsd xmm12, xmm10      # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    
    # f = (0.85 - beta) / (0.85 - 0.75)
    movsd xmm13, [.c085]    # 0.85
    subsd xmm13, xmm9       # 0.85 - beta
    movsd xmm14, [.c010]    # 0.10 = (0.85 - 0.75)
    divsd xmm13, xmm14      # f = (0.85 - beta) / 0.10
    
    # f = min(f, 1.0)
    movsd xmm15, [.one]
    minsd xmm13, xmm15
    
    # f = max(f, 0.0)
    xorpd xmm15, xmm15
    maxsd xmm13, xmm15      # f is now in xmm13
    
    # Check if Q(ii + 1, VELX) < Q(ii - 1, VELX)
    mov rax, r9
    add rax, 1
    add rax, 3
    imul rax, rcx
    add rax, 1              # VELX = 1
    movsd xmm1, [rsi + rax * 8]    # Q(ii + 1, VELX)
    
    mov rax, r9
    sub rax, 1
    add rax, 3
    imul rax, rcx
    add rax, 1
    movsd xmm2, [rsi + rax * 8]    # Q(ii - 1, VELX)
    
    comisd xmm1, xmm2
    jae .else_branch        # if not (<), go to else
    
    # Then branch: fz = (0.75 - z) / (0.75 - 0.25)
    movsd xmm15, [.c075]    # 0.75
    subsd xmm15, xmm12      # 0.75 - z
    movsd xmm14, [.c050]    # 0.50 = (0.75 - 0.25)
    divsd xmm15, xmm14      # fz = (0.75 - z) / 0.50
    
    # fz = min(fz, 1.0)
    movsd xmm14, [.one]
    minsd xmm15, xmm14
    
    # f = max(f, fz)
    maxsd xmm13, xmm15
    jmp .end_vel_check
    
.else_branch:
    # f = 1.0
    movsd xmm13, [.one]
    
.end_vel_check:
    # m = min(m, f)
    minsd xmm0, xmm13
    
    inc r9
    cmp r9, r8
    jle .loop_ii
    
.done_ii:
    # Store m into flat[i]
    mov rax, r8
    movsd [rdx + rax * 8], xmm0
    
    inc r8
    jmp .loop_i
    
.done_i:
.exit:
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .data
.align 8
.one:      .double 1.0
.epsilon:  .double 1e-99
.c085:     .double 0.85
.c075:     .double 0.75
.c010:     .double 0.10
.c050:     .double 0.50
