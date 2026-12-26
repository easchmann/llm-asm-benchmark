.globl spark_shockdetect
.text

spark_shockdetect:
    # rdi = n, rsi = q, xmm0 = tiny, rdx = shock
    
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp
    
    movsd %xmm0, %xmm13          # tiny
    movsd .Lhalf(%rip), %xmm14   # 0.5
    movsd .Lone_ten(%rip), %xmm15 # 0.1
    
    xorq  %r14, %r14             # i = 0
    movq  %rdi, %r15             # n
    
.Lloop:
    cmpq  %r15, %r14
    jge   .Ldone
    
    # Compute base offset for cell i: 56*(i+1)
    movq  %r14, %rax
    incq  %rax                   # i+1
    imulq $56, %rax, %rax        # 56*(i+1)
    addq  %rsi, %rax             # &q[7*(i+1)]
    
    # cell i-1 is at q + 56*i = rax - 56
    movq  %rax, %r8
    subq  $56, %r8               # &q[7*i] = cell i-1
    # cell i is at rax
    movq  %rax, %r9
    # cell i+1 is at rax + 56
    movq  %rax, %r10
    addq  $56, %r10              # &q[7*(i+2)] = cell i+1
    
    # Load cell i-1 data: rho, u, p, gamma (offsets 0, 8, 32, 40)
    movsd (%r8), %xmm0           # rho_{i-1}
    movsd 8(%r8), %xmm1          # u_{i-1}
    movsd 32(%r8), %xmm2         # p_{i-1}
    movsd 40(%r8), %xmm3         # gamma_{i-1}
    
    # Load cell i data
    movsd (%r9), %xmm4           # rho_i
    movsd 8(%r9), %xmm5          # u_i
    movsd 32(%r9), %xmm6         # p_i
    movsd 40(%r9), %xmm7         # gamma_i
    
    # Load cell i+1 data
    movsd (%r10), %xmm8          # rho_{i+1}
    movsd 8(%r10), %xmm9         # u_{i+1}
    movsd 32(%r10), %xmm10       # p_{i+1}
    movsd 40(%r10), %xmm11       # gamma_{i+1}
    
    # Compute c_{i-1} = sqrt(gamma*p / max(rho, tiny))
    movsd %xmm3, %xmm12
    mulsd %xmm2, %xmm12          # gamma*p
    movsd %xmm0, %xmm0
    comisd %xmm13, %xmm0
    ja    .Luse_rho_prev
    movsd %xmm13, %xmm0
.Luse_rho_prev:
    divsd %xmm0, %xmm12
    sqrtsd %xmm12, %xmm12        # c_{i-1}
    
    # Compute c_i
    movsd %xmm7, %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm4, %xmm1
    comisd %xmm13, %xmm1
    ja    .Luse_rho_cur
    movsd %xmm13, %xmm1
.Luse_rho_cur:
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0          # c_i
    
    # Compute c_{i+1}
    movsd %xmm11, %xmm1
    mulsd %xmm10, %xmm1
    movsd %xmm8, %xmm2
    comisd %xmm13, %xmm2
    ja    .Luse_rho_next
    movsd %xmm13, %xmm2
.Luse_rho_next:
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1          # c_{i+1}
    
    # c_min = min(c_{i-1}, c_i, c_{i+1})
    minsd %xmm0, %xmm12
    minsd %xmm1, %xmm12          # xmm12 = c_min
    
    # p_min = min(p_{i-1}, p_i, p_{i+1})
    movsd %xmm2, %xmm0           # temporarily
    movsd 32(%r8), %xmm1         # p_{i-1}
    movsd 32(%r9), %xmm2         # p_i
    movsd 32(%r10), %xmm3        # p_{i+1}
    minsd %xmm1, %xmm2           # min(p_i, p_{i-1})
    minsd %xmm3, %xmm2           # p_min
    
    # D_i = 0.5 * (u_{i+1} - u_{i-1})
    movsd 8(%r10), %xmm1         # u_{i+1}
    subsd 8(%r8), %xmm1          # u_{i+1} - u_{i-1}
    mulsd %xmm14, %xmm1          # D_i
    
    # G_i = |0.5 * (p_{i+1} - p_{i-1})|
    movsd 32(%r10), %xmm3        # p_{i+1}
    subsd 32(%r8), %xmm3         # p_{i+1} - p_{i-1}
    mulsd %xmm14, %xmm3          # 0.5 * (p_{i+1} - p_{i-1})
    andpd .Labs_mask(%rip), %xmm3 # absolute value
    
    # Check G_i >= 0.5 * p_min
    mulsd %xmm14, %xmm2          # 0.5 * p_min
    comisd %xmm2, %xmm3
    jb    .Lno_shock
    
    # Check D_i <= -0.1 * c_min
    mulsd %xmm15, %xmm12         # 0.1 * c_min
    xorpd %xmm0, %xmm0
    subsd %xmm12, %xmm0          # -0.1 * c_min
    comisd %xmm0, %xmm1
    ja    .Lno_shock
    
    # shock[i] = 1
    movq  $1, (%rdx,%r14,8)
    jmp   .Lnext
    
.Lno_shock:
    movq  $0, (%rdx,%r14,8)
    
.Lnext:
    incq  %r14
    jmp   .Lloop
    
.Ldone:
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.section .rodata
.align 16
.Lhalf:    .double 0.5
.Lone_ten: .double 0.1
.Labs_mask: .octa 0x7fffffffffffffff
