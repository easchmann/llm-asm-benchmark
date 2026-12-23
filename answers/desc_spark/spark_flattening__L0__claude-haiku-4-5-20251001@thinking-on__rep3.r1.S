.text
.globl spark_flattening

spark_flattening:
    # rdi = n (long)
    # rsi = q (const double *)
    # rdx = flat (double *)
    
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    
    mov %rdi, %r12          # n
    mov %rsi, %r13          # q
    mov %rdx, %r14          # flat
    
    xor %r8d, %r8d          # i = 0
    
.L_outer_loop:
    cmp %r8d, %r12d
    jge .L_done
    
    movsd .L_one(%rip), %xmm0   # m = 1.0
    
    mov %r8d, %r9d
    sub $1, %r9d            # ii = i - 1
    
.L_inner_loop:
    mov %r8d, %r10d
    add $2, %r10d
    cmp %r9d, %r10d
    jle .L_next_i
    
    # Calculate Q(ii, PRES) byte offset: 56*ii + 200
    mov %r9, %rax
    imul $56, %rax
    add $200, %rax
    mov %rax, -8(%rbp)
    
    # dp = Q(ii+1, PRES) - Q(ii-1, PRES)
    mov %rax, %rcx
    add $56, %rcx
    movsd (%r13, %rcx), %xmm1
    
    mov %rax, %rcx
    sub $56, %rcx
    movsd (%r13, %rcx), %xmm2
    subsd %xmm2, %xmm1
    
    # ad = |dp|
    movsd .L_sign_mask(%rip), %xmm3
    andpd %xmm3, %xmm1
    movsd %xmm1, -24(%rbp)
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    mov -8(%rbp), %rax
    mov %rax, %rcx
    add $112, %rcx
    movsd (%r13, %rcx), %xmm1
    
    mov %rax, %rcx
    sub $112, %rcx
    movsd (%r13, %rcx), %xmm2
    subsd %xmm2, %xmm1
    
    # ad2 = |dp2|
    movsd .L_sign_mask(%rip), %xmm3
    andpd %xmm3, %xmm1
    movsd %xmm1, -32(%rbp)
    
    # beta = ad / max(ad2, 1e-99)
    movsd .L_min_val(%rip), %xmm2
    maxsd %xmm2, %xmm1
    movsd -24(%rbp), %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, -40(%rbp)
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    mov -8(%rbp), %rax
    movsd (%r13, %rax), %xmm1   # Q(ii, PRES)
    mov %rax, %rcx
    add $8, %rcx
    movsd (%r13, %rcx), %xmm2   # Q(ii, GAMC)
    mulsd %xmm2, %xmm1
    movsd -24(%rbp), %xmm2
    divsd %xmm1, %xmm2
    movsd %xmm2, -48(%rbp)
    
    # f = (0.85 - beta) / 0.1
    movsd .L_0_85(%rip), %xmm1
    movsd -40(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd .L_0_1(%rip), %xmm2
    divsd %xmm2, %xmm1
    
    # f = min(f, 1.0)
    movsd .L_one(%rip), %xmm2
    minsd %xmm2, %xmm1
    
    # f = max(f, 0.0)
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, -56(%rbp)
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    mov -8(%rbp), %rax
    mov %rax, %rcx
    add $32, %rcx
    movsd (%r13, %rcx), %xmm1
    
    mov %rax, %rcx
    sub $80, %rcx
    movsd (%r13, %rcx), %xmm2
    
    comisd %xmm2, %xmm1
    jae .L_else
    
.L_then:
    # fz = (0.75 - z) / 0.5
    movsd .L_0_75(%rip), %xmm1
    movsd -48(%rbp), %xmm2
    subsd %xmm2, %xmm1
    movsd .L_0_5(%rip), %xmm2
    divsd %xmm2, %xmm1
    
    # fz = min(fz, 1.0)
    movsd .L_one(%rip), %xmm2
    minsd %xmm2, %xmm1
    
    # f = max(f, fz)
    movsd -56(%rbp), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm2, -56(%rbp)
    jmp .L_update_m
    
.L_else:
    movsd .L_one(%rip), %xmm1
    movsd %xmm1, -56(%rbp)
    
.L_update_m:
    movsd -56(%rbp), %xmm1
    minsd %xmm1, %xmm0
    
    add $1, %r9d
    jmp .L_inner_loop
    
.L_next_i:
    mov %r8, %rax
    movsd %xmm0, (%r14, %rax, 8)
    
    add $1, %r8d
    jmp .L_outer_loop
    
.L_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.L_one:
    .double 1.0
.L_0_85:
    .double 0.85
.L_0_75:
    .double 0.75
.L_0_1:
    .double 0.1
.L_0_5:
    .double 0.5
.L_min_val:
    .double 1e-99
.L_sign_mask:
    .quad 0x7fffffffffffffff
