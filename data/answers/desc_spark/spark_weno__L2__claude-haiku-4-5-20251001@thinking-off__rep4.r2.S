.section .rodata
.align 8
const_1_3:        .double 0.3333333333333333
const_7_6:        .double 1.1666666666666667
const_11_6:       .double 1.8333333333333333
const_5_6:        .double 0.8333333333333333
const_1_6:        .double 0.1666666666666667
const_13_12:      .double 1.0833333333333333
const_1_4:        .double 0.25
const_eps:        .double 1.0e-36
const_0_1:        .double 0.1
const_0_6:        .double 0.6
const_0_3:        .double 0.3
const_1:          .double 1.0
const_2:          .double 2.0
const_3:          .double 3.0
const_4:          .double 4.0
const_0:          .double 0.0
abs_mask:         .quad 0x7fffffffffffffff
sign_mask:        .quad 0x8000000000000000

.text
.globl spark_weno
.type spark_weno, @function

spark_weno:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, -136(%rbp)    # n
    mov %rsi, -144(%rbp)    # q
    mov %rdx, -152(%rbp)    # flat
    movsd %xmm0, -160(%rbp) # smalldens
    movsd %xmm1, -168(%rbp) # smallpres
    mov %r8, -176(%rbp)     # qm
    mov %r9, -184(%rbp)     # qp
    
    xor %r10, %r10          # i = 0
    
.cell_loop:
    mov -136(%rbp), %rax
    cmp %r10, %rax
    jle .exit
    
    xor %r11, %r11          # v = 0
    
.var_loop:
    cmp $7, %r11
    jge .next_cell
    
    # Load q values
    mov -144(%rbp), %rsi    # q
    mov %r10, %rax
    add $2, %rax
    imul $7, %rax
    add %r11, %rax
    
    # Get indices for stencil
    mov %r10, %rbx
    sub $2, %rbx
    add $2, %rbx
    imul $7, %rbx
    add %r11, %rbx
    movsd (%rsi,%rbx), %xmm2  # q[i-2]
    
    mov %r10, %rbx
    dec %rbx
    add $2, %rbx
    imul $7, %rbx
    add %r11, %rbx
    movsd (%rsi,%rbx), %xmm3  # q[i-1]
    
    mov %r10, %rbx
    add $2, %rbx
    imul $7, %rbx
    add %r11, %rbx
    movsd (%rsi,%rbx), %xmm4  # q[i]
    
    mov %r10, %rbx
    inc %rbx
    add $2, %rbx
    imul $7, %rbx
    add %r11, %rbx
    movsd (%rsi,%rbx), %xmm5  # q[i+1]
    
    mov %r10, %rbx
    add $2, %rbx
    add $2, %rbx
    imul $7, %rbx
    add %r11, %rbx
    movsd (%rsi,%rbx), %xmm6  # q[i+2]
    
    # Compute P candidates
    movsd const_1_3(%rip), %xmm0
    mulsd %xmm2, %xmm0
    movsd const_7_6(%rip), %xmm1
    mulsd %xmm3, %xmm1
    movsd const_11_6(%rip), %xmm7
    mulsd %xmm4, %xmm7
    subsd %xmm1, %xmm0
    addsd %xmm7, %xmm0
    movsd %xmm0, -8(%rbp)   # P1
    
    movsd const_1_6(%rip), %xmm0
    mulsd %xmm3, %xmm0
    movsd sign_mask(%rip), %xmm1
    xorpd %xmm1, %xmm0     # negate
    movsd const_5_6(%rip), %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm0
    movsd const_1_3(%rip), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -16(%rbp)  # P2
    
    movsd const_1_3(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd const_5_6(%rip), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    movsd const_1_6(%rip), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -24(%rbp)  # P3
    
    # Compute M candidates
    movsd const_1_6(%rip), %xmm0
    mulsd %xmm2, %xmm0
    movsd sign_mask(%rip), %xmm1
    xorpd %xmm1, %xmm0     # negate
    movsd const_5_6(%rip), %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd const_1_3(%rip), %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -32(%rbp)  # M1
    
    movsd const_1_3(%rip), %xmm0
    mulsd %xmm3, %xmm0
    movsd const_5_6(%rip), %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm0
    movsd const_1_6(%rip), %xmm1
    mulsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -40(%rbp)  # M2
    
    movsd const_11_6(%rip), %xmm0
    mulsd %xmm4, %xmm0
    movsd const_7_6(%rip), %xmm1
    mulsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    movsd const_1_3(%rip), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -48(%rbp)  # M3
    
    # Compute betas
    movsd %xmm2, %xmm0
    movsd const_2(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm7, %xmm8
    subsd %xmm8, %xmm0
    addsd %xmm4, %xmm0
    mulsd %xmm0, %xmm0
    movsd const_13_12(%rip), %xmm1
    mulsd %xmm0, %xmm1
    
    movsd %xmm2, %xmm0
    movsd const_4(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm7, %xmm8
    subsd %xmm8, %xmm0
    movsd const_3(%rip), %xmm7
    movsd %xmm4, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm0
    mulsd %xmm0, %xmm0
    movsd const_1_4(%rip), %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm7, %xmm1
    movsd %xmm1, -56(%rbp)  # beta1
    
    movsd %xmm3, %xmm0
    movsd const_2(%rip), %xmm1
    movsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm0
    addsd %xmm5, %xmm0
    mulsd %xmm0, %xmm0
    movsd const_13_12(%rip), %xmm1
    mulsd %xmm0, %xmm1
    
    movsd %xmm3, %xmm0
    subsd %xmm5, %xmm0
    mulsd %xmm0, %xmm0
    movsd const_1_4(%rip), %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm7, %xmm1
    movsd %xmm1, -64(%rbp)  # beta2
    
    movsd %xmm4, %xmm0
    movsd const_2(%rip), %xmm1
    movsd %xmm5, %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm0
    addsd %xmm6, %xmm0
    mulsd %xmm0, %xmm0
    movsd const_13_12(%rip), %xmm1
    mulsd %xmm0, %xmm1
    
    movsd const_3(%rip), %xmm0
    movsd %xmm4, %xmm7
    mulsd %xmm0, %xmm7
    movsd const_4(%rip), %xmm0
    movsd %xmm5, %xmm8
    mulsd %xmm0, %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm6, %xmm7
    mulsd %xmm7, %xmm7
    movsd const_1_4(%rip), %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm1
    movsd %xmm1, -72(%rbp)  # beta3
    
    # tau5 = |beta1 - beta3|
    movsd -56(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    subsd %xmm1, %xmm0
    andpd abs_mask(%rip), %xmm0
    movsd %xmm0, -80(%rbp)  # tau5
    
    # Compute weights for right face
    movsd const_eps(%rip), %xmm7
    movsd -56(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -80(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd const_1(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd const_0_1(%rip), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -88(%rbp)  # alpha+_1
    
    movsd const_eps(%rip), %xmm7
    movsd -64(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -80(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd const_1(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd const_0_6(%rip), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -96(%rbp)  # alpha+_2
    
    movsd const_eps(%rip), %xmm7
    movsd -72(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -80(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd const_1(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd const_0_3(%rip), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -104(%rbp)  # alpha+_3
    
    # Sum alphas
    movsd -88(%rbp), %xmm0
    addsd -96(%rbp), %xmm0
    addsd -104(%rbp), %xmm0
    movsd %xmm0, -112(%rbp)
    
    # Compute omega+ and u+
    movsd -8(%rbp), %xmm0   # P1
    movsd -88(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    divsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd -16(%rbp), %xmm1  # P2
    movsd -96(%rbp), %xmm2
    movsd -112(%rbp), %xmm7
    divsd %xmm7, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -24(%rbp), %xmm1  # P3
    movsd -104(%rbp), %xmm2
    movsd -112(%rbp), %xmm7
    divsd %xmm7, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0     # sum omega+_k * P_k
    
    movsd -152(%rbp), %rsi  # flat
    movsd (%rsi,%r10,8), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd const_1(%rip), %xmm3
    subsd %xmm1, %xmm3
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm2     # u+
    movsd %xmm2, -120(%rbp)
    
    # Compute weights for left face and u-
    movsd const_eps(%rip), %xmm7
    movsd -56(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -80(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd const_1(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd const_0_3(%rip), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -88(%rbp)  # alpha-_1
    
    movsd const_eps(%rip), %xmm7
    movsd -64(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -80(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd const_1(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd const_0_6(%rip), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -96(%rbp)  # alpha-_2
    
    movsd const_eps(%rip), %xmm7
    movsd -72(%rbp), %xmm0
    addsd %xmm7, %xmm0
    movsd -80(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd const_1(%rip), %xmm0
    addsd %xmm1, %xmm0
    movsd const_0_1(%rip), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -104(%rbp)  # alpha-_3
    
    movsd -88(%rbp), %xmm0
    addsd -96(%rbp), %xmm0
    addsd -104(%rbp), %xmm0
    movsd %xmm0, -112(%rbp)
    
    movsd -32(%rbp), %xmm0  # M1
    movsd -88(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    divsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd -40(%rbp), %xmm1  # M2
    movsd -96(%rbp), %xmm2
    movsd -112(%rbp), %xmm7
    divsd %xmm7, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd -48(%rbp), %xmm1  # M3
    movsd -104(%rbp), %xmm2
    movsd -112(%rbp), %xmm7
    divsd %xmm7, %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0     # sum omega-_k * M_k
    
    movsd -152(%rbp), %rsi
    movsd (%rsi,%r10,8), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd const_1(%rip), %xmm3
    subsd %xmm1, %xmm3
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7
    addsd %xmm7, %xmm2     # u-
    movsd %xmm2, -128(%rbp)
    
    # Check (u+ - qi)(qi - u-) <= 0
    movsd -120(%rbp), %xmm0  # u+
    movsd %xmm4, %xmm1      # qi
    subsd %xmm1, %xmm0      # u+ - qi
    movsd %xmm1, %xmm2
    movsd -128(%rbp), %xmm3  # u-
    subsd %xmm3, %xmm2      # qi - u-
    mulsd %xmm2, %xmm0
    
    movsd const_0(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jp .clamp               # jump if unordered (NaN)
    jbe .no_clamp           # jump if <= 0
    
.clamp:
    movsd %xmm4, -120(%rbp) # u+ = qi
    movsd %xmm4, -128(%rbp) # u- = qi
    
.no_clamp:
    # Store qp[7*i+v] = u+
    mov -184(%rbp), %rsi    # qp
    mov %r10, %rax
    imul $7, %rax
    add %r11, %rax
    movsd -120(%rbp), %xmm0
    movsd %xmm0, (%rsi,%rax,8)
    
    # Store qm[7*i+v] = u-
    mov -176(%rbp), %rsi    # qm
    movsd -128(%rbp), %xmm0
    movsd %xmm0, (%rsi,%rax,8)
    
    inc %r11
    jmp .var_loop
    
.next_cell:
    inc %r10
    jmp .cell_loop
    
.exit:
    # Apply density and pressure floors
    xor %r10, %r10          # i = 0
    
.floor_loop:
    mov -136(%rbp), %rax
    cmp %r10, %rax
    jge .done
    
    # qm density floor
    mov -176(%rbp), %rsi
    mov %r10, %rax
    imul $7, %rax
    movsd (%rsi,%rax,8), %xmm0
    movsd -160(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax,8)
    
    # qm pressure floor (index 4)
    mov %r10, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%rsi,%rax,8), %xmm0
    movsd -168(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax,8)
    
    # qp density floor
    mov -184(%rbp), %rsi
    mov %r10, %rax
    imul $7, %rax
    movsd (%rsi,%rax,8), %xmm0
    movsd -160(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax,8)
    
    # qp pressure floor
    mov %r10, %rax
    imul $7, %rax
    add $4, %rax
    movsd (%rsi,%rax,8), %xmm0
    movsd -168(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax,8)
    
    inc %r10
    jmp .floor_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
