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
    jge .done_ii
    addq $1, %r9
    cmpq $3, %r9                # ii <= i+1, so i-1 <= ii <= i+1
    jg .done_ii
    subq $1, %r9
    
    # Actually iterate properly
    movq %r8, %r9
    subq $1, %r9                # ii = i - 1
    
.loop_ii_correct:
    movq %r8, %r10
    addq $2, %r10               # i + 1, so we want ii <= i+1
    cmpq %r10, %r9
    jg .done_ii
    
    # Calculate Q(ii + 1, PRES) - Q(ii - 1, PRES)
    movq %r9, %rax
    addq $1, %rax
    addq $3, %rax               # ii + 1 + 3
    imulq $56, %rax             # 7 * 8 = 56 bytes per cell
    addq $32, %rax              # PRES = 4, 4 * 8 = 32
    movsd (%rsi, %rax), %xmm1   # Q(ii + 1, PRES)
    
    movq %r9, %rax
    subq $1, %rax
    addq $3, %rax               # ii - 1 + 3
    imulq $56, %rax
    addq $32, %rax
    movsd (%rsi, %rax), %xmm2   # Q(ii - 1, PRES)
    
    subsd %xmm2, %xmm1          # dp = Q(ii + 1, PRES) - Q(ii - 1, PRES)
    
    # Load Q(ii + 2, PRES) - Q(ii - 2, PRES)
    movq %r9, %rax
    addq $2, %rax
    addq $3, %rax               # ii + 2 + 3
    imulq $56, %rax
    addq $32, %rax
    movsd (%rsi, %rax), %xmm3   # Q(ii + 2, PRES)
    
    movq %r9, %rax
    subq $2, %rax
    addq $3, %rax               # ii - 2 + 3
    imulq $56, %rax
    addq $32, %rax
    movsd (%rsi, %rax), %xmm4   # Q(ii - 2, PRES)
    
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
    xorpd .sign_bit(%rip), %xmm5
.abs_dp_done:
    
    # ad2 = |dp2|
    movsd %xmm3, %xmm7
    comisd %xmm6, %xmm7
    jbe .abs_dp2_neg
    movsd %xmm3, %xmm7
    jmp .abs_dp2_done
.abs_dp2_neg:
    movsd %xmm3, %xmm7
    xorpd .sign_bit(%rip), %xmm7
.abs_dp2_done:
    
    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movsd .epsilon(%rip), %xmm8
    comisd %xmm8, %xmm7
    ja .beta_use_ad2
    movsd %xmm8, %xmm7
.beta_use_ad2:
    movsd %xmm5, %xmm9
    divsd %xmm7, %xmm9
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    movq %r9, %rax
    addq $3, %rax
    imulq $56, %rax
    
    movq %rax, %r10
    addq $40, %r10              # GAMC = 5, 5 * 8 = 40
    movsd (%rsi, %r10), %xmm10
    
    movq %rax, %r11
    addq $32, %r11              # PRES = 4, 4 * 8 = 32
    movsd (%rsi, %r11), %xmm11
    
    mulsd %xmm11, %xmm10
    movsd %xmm5, %xmm12
    divsd %xmm10, %xmm12
    
    # f = (0.85 - beta) / (0.85 - 0.75)
    movsd .c085(%rip), %xmm13
    subsd %xmm9, %xmm13
    movsd .c010(%rip), %xmm14
    divsd %xmm14, %xmm13
    
    # f = min(f, 1.0)
    movsd .one(%rip), %xmm15
    minsd %xmm15, %xmm13
    
    # f = max(f, 0.0)
    xorpd %xmm15, %xmm15
    maxsd %xmm15, %xmm13
    
    # Check if Q(ii + 1, VELX) < Q(ii - 1, VELX)
    movq %r9, %rax
    addq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    addq $8, %rax               # VELX = 1, 1 * 8 = 8
    movsd (%rsi, %rax), %xmm1
    
    movq %r9, %rax
    subq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    addq $8, %rax
    movsd (%rsi, %rax), %xmm2
    
    comisd %xmm2, %xmm1
    jae .else_branch
    
    # Then branch
    movsd .c075(%rip), %xmm15
    subsd %xmm12, %xmm15
    movsd .c050(%rip), %xmm14
    divsd %xmm14, %xmm15
    
    movsd .one(%rip), %xmm14
    minsd %xmm14, %xmm15
    
    maxsd %xmm15, %xmm13
    jmp .end_vel_check
    
.else_branch:
    movsd .one(%rip), %xmm13
    
.end_vel_check:
    minsd %xmm13, %xmm0
    
    addq $1, %r9
    jmp .loop_ii_correct
    
.done_ii:
    movq %r8, %rax
    movsd %xmm0, (%rdx, %rax, 8)
    
    addq $1, %r8
    jmp .loop_i
    
.done_i:
.exit:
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
.sign_bit: .double -0.0
