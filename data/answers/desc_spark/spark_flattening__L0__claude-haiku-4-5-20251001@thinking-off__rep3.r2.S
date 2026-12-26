.globl spark_flattening
.section .text
.align 16

spark_flattening:
    # Arguments:
    # rdi = n
    # rsi = q (pointer to doubles)
    # rdx = flat (pointer to doubles)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    # rdi = n
    # rsi = q
    # rdx = flat
    
    testq %rdi, %rdi
    jle .exit
    
    xorq %r8, %r8               # i = 0
    
.loop_i:
    cmpq %rdi, %r8
    jge .done_i
    
    # m = 1.0
    movsd .one(%rip), %xmm0     # xmm0 = 1.0 (m)
    
    # Inner loop: ii from i-1 to i+1
    movq %r8, %r9
    subq $1, %r9                # r9 = ii start (i - 1)
    
.loop_ii:
    cmpq %r8, %r9
    jg .done_ii
    
    # Calculate indices for Q macro: Q(i, v) = q[7 * (i + 3) + v]
    
    # Load Q(ii + 1, PRES) - Q(ii - 1, PRES)
    movq %r9, %rax
    addq $1, %rax
    addq $3, %rax               # ii + 1 + 3
    movq $7, %rcx
    imulq %rcx, %rax
    addq $4, %rax               # PRES = 4
    movsd (%rsi, %rax, 8), %xmm1    # Q(ii + 1, PRES)
    
    movq %r9, %rax
    subq $1, %rax
    addq $3, %rax               # ii - 1 + 3
    imulq %rcx, %rax
    addq $4, %rax
    movsd (%rsi, %rax, 8), %xmm2    # Q(ii - 1, PRES)
    
    subsd %xmm2, %xmm1          # dp = Q(ii + 1, PRES) - Q(ii - 1, PRES)
    
    # Load Q(ii + 2, PRES) - Q(ii - 2, PRES)
    movq %r9, %rax
    addq $2, %rax
    addq $3, %rax               # ii + 2 + 3
    imulq %rcx, %rax
    addq $4, %rax
    movsd (%rsi, %rax, 8), %xmm3    # Q(ii + 2, PRES)
    
    movq %r9, %rax
    subq $2, %rax
    addq $3, %rax               # ii - 2 + 3
    imulq %rcx, %rax
    addq $4, %rax
    movsd (%rsi, %rax, 8), %xmm4    # Q(ii - 2, PRES)
    
    subsd %xmm4, %xmm3          # dp2 = Q(ii + 2, PRES) - Q(ii - 2, PRES)
    
    # ad = |dp|
    movsd %xmm1, %xmm5
    xorpd %xmm6, %xmm6
    comisd %xmm6, %xmm5
    jbe .abs_dp_neg
    movsd %xmm1, %xmm5
    jmp .abs_dp_done
.abs_dp_neg:
    movsd %xmm1, %xmm5
    xorpd .sign_bit(%rip), %xmm5    # negate by XORing with sign bit
.abs_dp_done:
    
    # ad2 = |dp2|
    movsd %xmm3, %xmm7
    comisd %xmm6, %xmm7
    jbe .abs_dp2_neg
    movsd %xmm3, %xmm7
    jmp .abs_dp2_done
.abs_dp2_neg:
    movsd %xmm3, %xmm7
    xorpd .sign_bit(%rip), %xmm7    # negate by XORing with sign bit
.abs_dp2_done:
    
    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movsd .epsilon(%rip), %xmm8  # 1e-99
    comisd %xmm8, %xmm7
    ja .beta_use_ad2
    movsd %xmm8, %xmm7
.beta_use_ad2:
    movsd %xmm5, %xmm9
    divsd %xmm7, %xmm9          # beta = ad / ad2
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    movq %r9, %rax
    addq $3, %rax               # ii + 3
    imulq %rcx, %rax
    
    movq %rax, %r10
    addq $5, %r10               # GAMC = 5
    movsd (%rsi, %r10, 8), %xmm10   # Q(ii, GAMC)
    
    movq %rax, %r11
    addq $4, %r11               # PRES = 4
    movsd (%rsi, %r11, 8), %xmm11   # Q(ii, PRES)
    
    mulsd %xmm11, %xmm10        # Q(ii, GAMC) * Q(ii, PRES)
    movsd %xmm5, %xmm12
    divsd %xmm10, %xmm12        # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    
    # f = (0.85 - beta) / (0.85 - 0.75)
    movsd .c085(%rip), %xmm13   # 0.85
    subsd %xmm9, %xmm13         # 0.85 - beta
    movsd .c010(%rip), %xmm14   # 0.10 = (0.85 - 0.75)
    divsd %xmm14, %xmm13        # f = (0.85 - beta) / 0.10
    
    # f = min(f, 1.0)
    movsd .one(%rip), %xmm15
    minsd %xmm15, %xmm13
    
    # f = max(f, 0.0)
    xorpd %xmm15, %xmm15
    maxsd %xmm15, %xmm13        # f is now in xmm13
    
    # Check if Q(ii + 1, VELX) < Q(ii - 1, VELX)
    movq %r9, %rax
    addq $1, %rax
    addq $3, %rax
    imulq %rcx, %rax
    addq $1, %rax               # VELX = 1
    movsd (%rsi, %rax, 8), %xmm1    # Q(ii + 1, VELX)
    
    movq %r9, %rax
    subq $1, %rax
    addq $3, %rax
    imulq %rcx, %rax
    addq $1, %rax
    movsd (%rsi, %rax, 8), %xmm2    # Q(ii - 1, VELX)
    
    comisd %xmm2, %xmm1
    jae .else_branch            # if not (<), go to else
    
    # Then branch: fz = (0.75 - z) / (0.75 - 0.25)
    movsd .c075(%rip), %xmm15   # 0.75
    subsd %xmm12, %xmm15        # 0.75 - z
    movsd .c050(%rip), %xmm14   # 0.50 = (0.75 - 0.25)
    divsd %xmm14, %xmm15        # fz = (0.75 - z) / 0.50
    
    # fz = min(fz, 1.0)
    movsd .one(%rip), %xmm14
    minsd %xmm14, %xmm15
    
    # f = max(f, fz)
    maxsd %xmm15, %xmm13
    jmp .end_vel_check
    
.else_branch:
    # f = 1.0
    movsd .one(%rip), %xmm13
    
.end_vel_check:
    # m = min(m, f)
    minsd %xmm13, %xmm0
    
    addq $1, %r9
    cmpq %r8, %r9
    jle .loop_ii
    
.done_ii:
    # Store m into flat[i]
    movq %r8, %rax
    movsd %xmm0, (%rdx, %rax, 8)
    
    addq $1, %r8
    jmp .loop_i
    
.done_i:
.exit:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .data
.align 8
.one:      .double 1.0
.epsilon:  .double 1e-99
.c085:     .double 0.85
.c075:     .double 0.75
.c010:     .double 0.10
.c050:     .double 0.50
.sign_bit: .quad 0x8000000000000000
