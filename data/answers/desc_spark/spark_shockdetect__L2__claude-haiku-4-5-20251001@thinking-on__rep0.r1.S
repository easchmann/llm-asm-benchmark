.globl spark_shockdetect

spark_shockdetect:
    # %rdi = n, %rsi = q, %xmm0 = tiny, %rcx = shock
    
    cmpq $1, %rdi
    jl .done
    
    pushq %rbx
    pushq %r12
    subq $16, %rsp
    
    # Store tiny at (%rsp)
    movsd %xmm0, (%rsp)
    
    xorq %r8, %r8  # i = 0
    
.main_loop:
    cmpq %rdi, %r8
    jge .loop_end
    
    # Calculate byte offset for cell i-1 (base = 56*i)
    movq %r8, %rax
    imulq $56, %rax
    
    # Load cell i-1
    movsd (%rsi, %rax), %xmm1       # rho_{i-1}
    movsd 8(%rsi, %rax), %xmm2      # u_{i-1}
    movsd 32(%rsi, %rax), %xmm3     # p_{i-1}
    movsd 40(%rsi, %rax), %xmm4     # gamma_{i-1}
    
    # Load cell i
    movsd 56(%rsi, %rax), %xmm5     # rho_i
    movsd 64(%rsi, %rax), %xmm6     # u_i
    movsd 88(%rsi, %rax), %xmm7     # p_i
    movsd 96(%rsi, %rax), %xmm8     # gamma_i
    
    # Load cell i+1
    movsd 112(%rsi, %rax), %xmm9    # rho_{i+1}
    movsd 120(%rsi, %rax), %xmm10   # u_{i+1}
    movsd 144(%rsi, %rax), %xmm11   # p_{i+1}
    movsd 152(%rsi, %rax), %xmm12   # gamma_{i+1}
    
    movsd (%rsp), %xmm13  # tiny
    
    # c_{i-1}
    movsd %xmm1, %xmm14
    maxsd %xmm13, %xmm14
    movsd %xmm3, %xmm15
    mulsd %xmm4, %xmm15
    divsd %xmm14, %xmm15
    sqrtsd %xmm15, %xmm15
    movsd %xmm15, 8(%rsp)
    
    # c_i
    movsd %xmm5, %xmm14
    maxsd %xmm13, %xmm14
    movsd %xmm7, %xmm0
    mulsd %xmm8, %xmm0
    divsd %xmm14, %xmm0
    sqrtsd %xmm0, %xmm0
    # c_i in xmm0
    
    # c_{i+1}
    movsd %xmm9, %xmm14
    maxsd %xmm13, %xmm14
    movsd %xmm11, %xmm15
    mulsd %xmm12, %xmm15
    divsd %xmm14, %xmm15
    sqrtsd %xmm15, %xmm15
    # c_{i+1} in xmm15
    
    # p_min = min(p_{i-1}, p_i, p_{i+1})
    movsd %xmm3, %xmm14
    minsd %xmm7, %xmm14
    minsd %xmm11, %xmm14
    # p_min in xmm14
    
    # c_min = min(c_{i-1}, c_i, c_{i+1})
    movsd 8(%rsp), %xmm4  # c_{i-1}
    minsd %xmm0, %xmm4
    minsd %xmm15, %xmm4
    # c_min in xmm4
    
    # D_i = (1/2)(u_{i+1} - u_{i-1})
    movsd %xmm10, %xmm12
    subsd %xmm2, %xmm12
    movq $0x3FE0000000000000, %r12
    movq %r12, %xmm13
    mulsd %xmm13, %xmm12
    # D_i in xmm12
    
    # G_i = |(1/2)(p_{i+1} - p_{i-1})|
    movsd %xmm11, %xmm11
    subsd %xmm3, %xmm11
    mulsd %xmm13, %xmm11
    # Get absolute value
    movq %xmm11, %r9
    movq $0x7FFFFFFFFFFFFFFF, %r10
    andq %r10, %r9
    movq %r9, %xmm11
    # G_i in xmm11
    
    # Check: G_i >= 0.5 * p_min
    movsd %xmm14, %xmm9
    mulsd %xmm13, %xmm9
    comisd %xmm9, %xmm11
    jb .shock_zero
    
    # Check: D_i <= -0.1 * c_min
    movq $0xBFB9999999999999, %r12
    movq %r12, %xmm9
    movsd %xmm4, %xmm10
    mulsd %xmm9, %xmm10
    comisd %xmm10, %xmm12
    ja .shock_zero
    
    # Both true
    movq $1, (%rcx, %r8, 8)
    jmp .next_iter
    
.shock_zero:
    movq $0, (%rcx, %r8, 8)
    
.next_iter:
    incq %r8
    jmp .main_loop
    
.loop_end:
    addq $16, %rsp
    popq %r12
    popq %rbx
    
.done:
    ret
