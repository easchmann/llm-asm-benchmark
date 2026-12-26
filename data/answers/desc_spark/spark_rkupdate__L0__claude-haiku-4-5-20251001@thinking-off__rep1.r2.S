.att_syntax prefix
.globl spark_rkupdate

spark_rkupdate:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    
    # Arguments via System V AMD64 ABI:
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # r8d/r8 = dt (in xmm0)
    # r9d/r9 = dx (in xmm1)
    # xmm2 = c1
    # xmm3 = c2
    # xmm4 = c3
    # xmm5 = smalldens
    # xmm6 = smalle
    
    # Compute r = dt / dx
    movsd %xmm0, %xmm7
    divsd %xmm1, %xmm7
    
    # Save constants
    movsd %xmm2, 0(%rsp)    # c1
    movsd %xmm3, 8(%rsp)    # c2
    movsd %xmm4, 16(%rsp)   # c3
    movsd %xmm7, 24(%rsp)   # r
    movsd %xmm5, 32(%rsp)   # smalldens
    movsd %xmm6, 40(%rsp)   # smalle
    
    xorq %r8, %r8           # i = 0
    
.loop_i:
    cmpq %rdi, %r8
    jge .done
    
    movq %r8, %r9
    imulq $6, %r9           # 6*i
    movq %r8, %r10
    imulq $5, %r10          # 5*i
    
    # Load s0 and compute u0
    movsd (%rsi, %r9), %xmm0
    movsd 8(%rsi, %r9), %xmm1
    movsd 16(%rsi, %r9), %xmm2
    movsd 24(%rsi, %r9), %xmm3
    movsd 32(%rsi, %r9), %xmm4
    
    movsd %xmm0, 48(%rsp)
    movapd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 56(%rsp)
    movapd %xmm0, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm10, 64(%rsp)
    movapd %xmm0, %xmm10
    mulsd %xmm3, %xmm10
    movsd %xmm10, 72(%rsp)
    movapd %xmm0, %xmm10
    mulsd %xmm4, %xmm10
    movsd %xmm10, 80(%rsp)
    
    # Load s and compute us
    movsd (%rdx, %r9), %xmm0
    movsd 8(%rdx, %r9), %xmm1
    movsd 16(%rdx, %r9), %xmm2
    movsd 24(%rdx, %r9), %xmm3
    movsd 32(%rdx, %r9), %xmm4
    
    movsd %xmm0, 88(%rsp)
    movapd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 96(%rsp)
    movapd %xmm0, %xmm10
    mulsd %xmm2, %xmm10
    movsd %xmm10, 104(%rsp)
    movapd %xmm0, %xmm10
    mulsd %xmm3, %xmm10
    movsd %xmm10, 112(%rsp)
    movapd %xmm0, %xmm10
    mulsd %xmm4, %xmm10
    movsd %xmm10, 120(%rsp)
    
    xorq %r11, %r11         # v = 0
    
.loop_v:
    cmpq $5, %r11
    jge .end_loop_v
    
    # fr[v] - fl[v]
    movq %r10, %rax
    addq %r11, %rax
    movsd (%rcx, %rax, 8), %xmm0       # fr[v]
    movsd (%rcx, %r10, 8), %xmm1       # fl[v]
    subsd %xmm1, %xmm0
    
    # Negate and multiply by r
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    pxor %xmm1, %xmm1
    subsd %xmm0, %xmm1
    
    # Compute u[v]
    movsd 48(%rsp, %r11, 8), %xmm0     # u0[v]
    movsd 88(%rsp, %r11, 8), %xmm2     # us[v]
    movsd 0(%rsp), %xmm3               # c1
    movsd 8(%rsp), %xmm4               # c2
    movsd 16(%rsp), %xmm5              # c3
    
    mulsd %xmm3, %xmm0
    mulsd %xmm4, %xmm2
    addsd %xmm2, %xmm0
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    
    movsd %xmm0, 128(%rsp, %r11, 8)
    
    addq $1, %r11
    jmp .loop_v
    
.end_loop_v:
    
    movsd 128(%rsp), %xmm0
    movsd 32(%rsp), %xmm1
    comisd %xmm1, %xmm0
    ja .rho_skip
    movsd %xmm1, %xmm0
.rho_skip:
    movsd %xmm0, 168(%rsp)
    
    movsd 136(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 176(%rsp)
    
    movsd 144(%rsp), %xmm2
    divsd %xmm0, %xmm2
    movsd %xmm2, 184(%rsp)
    
    movsd 152(%rsp), %xmm3
    divsd %xmm0, %xmm3
    movsd %xmm3, 192(%rsp)
    
    movsd 160(%rsp), %xmm4
    divsd %xmm0, %xmm4
    
    movsd 40(%rsp), %xmm5
    comisd %xmm4, %xmm5
    jbe .e_skip
    movsd %xmm5, %xmm4
.e_skip:
    movsd %xmm4, 200(%rsp)
    
    movsd 176(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    movsd 184(%rsp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 192(%rsp), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    
    movsd .LC0(%rip), %xmm2
    mulsd %xmm2, %xmm1
    movsd 200(%rsp), %xmm0
    subsd %xmm1, %xmm0
    
    movsd 40(%rsp), %xmm5
    comisd %xmm0, %xmm5
    jbe .ei_skip
    movsd %xmm5, %xmm0
.ei_skip:
    
    movq %r8, %r9
    imulq $6, %r9
    
    movsd 168(%rsp), %xmm1
    movsd %xmm1, (%rdx, %r9)
    movsd 176(%rsp), %xmm1
    movsd %xmm1, 8(%rdx, %r9)
    movsd 184(%rsp), %xmm1
    movsd %xmm1, 16(%rdx, %r9)
    movsd 192(%rsp), %xmm1
    movsd %xmm1, 24(%rdx, %r9)
    movsd 200(%rsp), %xmm1
    movsd %xmm1, 32(%rdx, %r9)
    movsd %xmm0, 40(%rdx, %r9)
    
    addq $1, %r8
    jmp .loop_i
    
.done:
    leave
    ret

.section .rodata
.LC0:
    .double 0.5
