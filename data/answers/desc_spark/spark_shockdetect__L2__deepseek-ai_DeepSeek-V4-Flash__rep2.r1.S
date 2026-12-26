.globl spark_shockdetect
.text

spark_shockdetect:
    # rdi = n
    # rsi = q
    # xmm0 = tiny
    # rdx = shock
    
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp
    
    # Store tiny
    movsd %xmm0, %xmm13
    
    # Constants
    movsd .Lhalf(%rip), %xmm14
    movsd .Lone_ten(%rip), %xmm15
    
    xorl  %r14d, %r14d          # i = 0
    movq  %rdi, %r15            # n
    
.Lloop:
    cmpq  %r15, %r14
    jge   .Ldone
    
    # Compute pointers to q[7*(j+1)] for j = i-1, i, i+1
    # j = i-1 => offset = 7*(i-1+1) = 7*i
    # j = i   => offset = 7*(i+1)   = 7*i+7
    # j = i+1 => offset = 7*(i+1+1) = 7*i+14
    
    leaq  0(%rsi,%r14,8), %r8    # base for q[7*i] (we'll multiply by 7 later)
    # Actually let's compute properly:
    movq  %r14, %rax
    imulq $7, %rax, %rax         # 7*i
    leaq  (%rsi,%rax,8), %r8     # q + 7*i*8 = q[7*i]
    
    # q for cell i-1 is at q + 7*i*8 (since i-1+1 = i)
    movq  %r8, %r9               # r9 = &q[7*i] (cell i-1)
    addq  $56, %r9               # +56 bytes = 7 doubles => cell i
    movq  %r9, %r10
    addq  $56, %r10              # cell i+1
    
    # Load data for cell i-1
    movsd (%r9), %xmm0           # rho_{i-1}
    movsd 8(%r9), %xmm1          # u_{i-1}
    movsd 32(%r9), %xmm2         # p_{i-1}
    movsd 40(%r9), %xmm3         # gamma_{i-1}
    
    # Load data for cell i
    movsd (%r10), %xmm4          # rho_i
    movsd 8(%r10), %xmm5         # u_i
    movsd 32(%r10), %xmm6        # p_i
    movsd 40(%r10), %xmm7        # gamma_i
    
    # Load data for cell i+1
    movsd (%r8), %xmm8           # rho_{i+1}
    movsd 8(%r8), %xmm9          # u_{i+1}
    movsd 32(%r8), %xmm10        # p_{i+1}
    movsd 40(%r8), %xmm11        # gamma_{i+1}
    
    # Compute c_{i-1} = sqrt(gamma_{i-1} * p_{i-1} / max(rho_{i-1}, tiny))
    movsd %xmm3, %xmm12
    mulsd %xmm2, %xmm12          # gamma*p
    movsd %xmm0, %xmm0           # rho
    comisd %xmm13, %xmm0
    ja    .Luse_rho_prev
    movsd %xmm13, %xmm0
.Luse_rho_prev:
    divsd %xmm0, %xmm12
    sqrtsd %xmm12, %xmm12        # c_{i-1}
    
    # Compute c_i
    movsd %xmm7, %xmm0
    mulsd %xmm6, %xmm0           # gamma*p
    movsd %xmm4, %xmm1
    comisd %xmm13, %xmm1
    ja    .Luse_rho_cur
    movsd %xmm13, %xmm1
.Luse_rho_cur:
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0          # c_i
    
    # Compute c_{i+1}
    movsd %xmm11, %xmm1
    mulsd %xmm10, %xmm1          # gamma*p
    movsd %xmm8, %xmm2
    comisd %xmm13, %xmm2
    ja    .Luse_rho_next
    movsd %xmm13, %xmm2
.Luse_rho_next:
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1          # c_{i+1}
    
    # c_min = min(c_{i-1}, c_i, c_{i+1})
    minsd %xmm0, %xmm12
    minsd %xmm1, %xmm12
    
    # p_min = min(p_{i-1}, p_i, p_{i+1})
    movsd %xmm6, %xmm2
    minsd %xmm2, %xmm2           # p_min = p_i
    minsd %xmm10, %xmm2          # p_min = min(p_min, p_{i+1})
    # Actually need correct order: min of three values
    movsd %xmm2, %xmm3
    movsd %xmm6, %xmm2
    minsd %xmm3, %xmm2
    movsd 32(%r9), %xmm3
    minsd %xmm3, %xmm2
    movsd 32(%r10), %xmm3
    minsd %xmm3, %xmm2           # p_min
    
    # D_i = 0.5 * (u_{i+1} - u_{i-1})
    movsd 8(%r8), %xmm3          # u_{i+1}
    subsd 8(%r9), %xmm3          # u_{i+1} - u_{i-1}
    mulsd %xmm14, %xmm3          # D_i
    
    # G_i = |0.5 * (p_{i+1} - p_{i-1})|
    movsd 32(%r8), %xmm4
    subsd 32(%r9), %xmm4
    mulsd %xmm14, %xmm4
    andpd .Labs_mask(%rip), %xmm4 # absolute value
    
    # Check G_i >= 0.5 * p_min
    mulsd %xmm14, %xmm2
    comisd %xmm2, %xmm4
    jb    .Lno_shock
    
    # Check D_i <= -0.1 * c_min
    mulsd %xmm15, %xmm12
    xorpd %xmm5, %xmm5
    subsd %xmm12, %xmm5          # -0.1*c_min
    comisd %xmm5, %xmm3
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
.align 8
.Lhalf:    .double 0.5
.Lone_ten: .double 0.1
.Labs_mask: .quad 0x7fffffffffffffff
