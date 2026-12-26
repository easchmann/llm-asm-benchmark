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
    pushq %r15
    subq $8, %rsp                # Align stack to 16 bytes
    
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
    cmpq $3, %r9                # ii <= i+1, which is r8+1, so r9 <= r8+1
    jg .done_ii                 # When r9 > r8+1, we're done
    
    movq %r8, %r10
    cmpq %r10, %r9
    jl .ii_minus_1
    cmpq %r10, %r9
    je .ii_equal
    cmpq %r10, %r9
    jg .ii_plus_1
    
.ii_minus_1:
    # ii = i - 1
    movq %r8, %r11
    decq %r11                   # r11 = i - 1
    jmp .ii_computed
    
.ii_equal:
    # ii = i
    movq %r8, %r11              # r11 = i
    jmp .ii_computed
    
.ii_plus_1:
    # ii = i + 1
    movq %r8, %r11
    incq %r11                   # r11 = i + 1
    jmp .ii_computed
    
.ii_computed:
    # Now r11 = ii
    
    # Calculate Q(ii + 1, PRES) - Q(ii - 1, PRES)
    # Q(idx, field) = q[7 * (idx + 3) + field]
    # PRES = 4, so PRES offset = 4 * 8 = 32
    
    movq %r11, %rax
    addq $4, %rax               # ii + 1 + 3
    imulq $56, %rax             # 7 * 8 = 56 bytes per cell
    addq $32, %rax              # PRES offset
    movsd (%rsi, %rax), %xmm1   # Q(ii + 1, PRES)
    
    movq %r11, %rax
    addq $2, %rax               # ii - 1 + 3
    imulq $56, %rax
    addq $32, %rax
    movsd (%rsi, %rax), %xmm2   # Q(ii - 1, PRES)
    
    subsd %xmm2, %xmm1          # dp = Q(ii + 1, PRES) - Q(ii - 1, PRES)
    movsd %xmm1, %xmm5          # Save dp
    
    # Load Q(ii + 2, PRES) - Q(ii - 2, PRES)
    movq %r11, %rax
    addq $5, %rax               # ii + 2 + 3
    imulq $56, %rax
    addq $32, %rax
    movsd (%rsi, %rax), %xmm3   # Q(ii + 2, PRES)
    
    movq %r11, %rax
    addq $1, %rax               # ii - 2 + 3
    imulq $56, %rax
    addq $32, %rax
    movsd (%rsi, %rax), %xmm4   # Q(ii - 2, PRES)
    
    subsd %xmm4, %xmm3          # dp2 = Q(ii + 2, PRES) - Q(ii - 2, PRES)
    movsd %xmm3, %xmm6          # Save dp2
    
    # ad = |dp|
    movsd %xmm5, %xmm7
    movsd %xmm5, %xmm8
    xorpd %xmm9, %xmm9
    comisd %xmm9, %xmm8
    jbe .abs_dp_neg
    jmp .abs_dp_done
.abs_dp_neg:
    xorpd .sign_bit(%rip), %xmm7
.abs_dp_done:
    movsd %xmm7, %xmm10         # ad in xmm10
    
    # ad2 = |dp2|
    movsd %xmm6, %xmm11
    comisd %xmm9, %xmm11
    jbe .abs_dp2_neg
    jmp .abs_dp2_done
.abs_dp2_neg:
    xorpd .sign_bit(%rip), %xmm11
.abs_dp2_done:
    movsd %xmm11, %xmm12        # ad2 in xmm12
    
    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movsd .epsilon(%rip), %xmm13
    movsd %xmm12, %xmm14
    comisd %xmm13, %xmm14
    ja .beta_use_ad2
    movsd %xmm13, %xmm12
.beta_use_ad2:
    movsd %xmm10, %xmm15
    divsd %xmm12, %xmm15        # beta in xmm15
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    movq %r11, %rax
    addq $3, %rax
    imulq $56, %rax
    movq %rax, %r12
    
    movq %r12, %r13
    addq $40, %r13              # GAMC = 5, 5 * 8 = 40
    movsd (%rsi, %r13), %xmm1
    
    movq %r12, %r13
    addq $32, %r13              # PRES = 4, 4 * 8 = 32
    movsd (%rsi, %r13), %xmm2
    
    mulsd %xmm2, %xmm1
    movsd %xmm10, %xmm3
    divsd %xmm1, %xmm3
    movsd %xmm3, %xmm11         # z in xmm11
    
    # f = (0.85 - beta) / (0.85 - 0.75) = (0.85 - beta) / 0.10
    movsd .c085(%rip), %xmm1
    subsd %xmm15, %xmm1
    movsd .c010(%rip), %xmm2
    divsd %xmm2, %xmm1
    movsd %xmm1, %xmm4          # f in xmm4
    
    # f = min(f, 1.0)
    movsd .one(%rip), %xmm2
    minsd %xmm2, %xmm4
    
    # f = max(f, 0.0)
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm4
    
    # Check if Q(ii + 1, VELX) < Q(ii - 1, VELX)
    # VELX = 1, so VELX offset = 1 * 8 = 8
    movq %r11, %rax
    addq $4, %rax               # ii + 1 + 3
    imulq $56, %rax
    addq $8, %rax               # VELX offset
    movsd (%rsi, %rax), %xmm1
    
    movq %r11, %rax
    addq $2, %rax               # ii - 1 + 3
    imulq $56, %rax
    addq $8, %rax
    movsd (%rsi, %rax), %xmm2
    
    comisd %xmm2, %xmm1
    jae .else_branch
    
    # Then branch: fz = (0.75 - z) / (0.75 - 0.25) = (0.75 - z) / 0.50
    movsd .c075(%rip), %xmm5
    subsd %xmm11, %xmm5
    movsd .c050(%rip), %xmm6
    divsd %xmm6, %xmm5
    movsd %xmm5, %xmm13         # fz in xmm13
    
    # fz = min(fz, 1.0)
    movsd .one(%rip), %xmm6
    minsd %xmm6, %xmm13
    
    # f = max(f, fz)
    maxsd %xmm13, %xmm4
    jmp .end_vel_check
    
.else_branch:
    movsd .one(%rip), %xmm4
    
.end_vel_check:
    # m = min(m, f)
    minsd %xmm4, %xmm0
    
    incq %r9
    jmp .loop_ii
    
.done_ii:
    movq %r8, %rax
    movsd %xmm0, (%rdx, %rax, 8)
    
    incq %r8
    jmp .loop_i
    
.done_i:
.exit:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.one:      .double 1.0
.epsilon:  .double 1e-99
.c085:     .double 0.85
.c075:     .double 0.75
.c010:     .double 0.10
.c050:     .double 0.50
.sign_bit: .quad 0x8000000000000000
