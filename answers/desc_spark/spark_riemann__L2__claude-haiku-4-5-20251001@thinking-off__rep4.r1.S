.global spark_riemann
.text
spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12        # n
    movq %rsi, %r13        # qm
    movq %rdx, %r14        # qp
    movq %rcx, %r10        # shock
    movq %r9, %r11         # flux
    # r8 = hybrid
    # xmm0 = tiny
    
    movsd %xmm0, (%rsp)   # Save tiny
    
    xorq %r15, %r15        # f = 0
    
.loop_faces:
    cmpq %r12, %r15
    jg .done
    
    # Indices: left cell is f-1, right cell is f
    # In qp/qm arrays, they're offset by 1 (cell -1 is at index 0)
    
    movq %r15, %rax
    addq $1, %rax
    imulq $7, %rax         # Left state index in qp (cell f-1)
    
    movq %r15, %rcx
    addq $1, %rcx
    imulq $7, %rcx         # Right state index in qm (cell f)
    
    # Load left state from qp[7*(f-1+1)+v] = qp[7*f+v]
    movsd (%r14,%rax,8), %xmm1       # rho_L
    movsd 8(%r14,%rax,8), %xmm2      # u_L
    movsd 16(%r14,%rax,8), %xmm3     # v_L
    movsd 24(%r14,%rax,8), %xmm4     # w_L
    movsd 32(%r14,%rax,8), %xmm5     # p_L
    movsd 40(%r14,%rax,8), %xmm6     # gamma_L
    movsd 48(%r14,%rax,8), %xmm7     # eps_L
    
    # Load right state from qm[7*(f+1)+v]
    movsd (%r13,%rcx,8), %xmm8        # rho_R
    movsd 8(%r13,%rcx,8), %xmm9       # u_R
    movsd 16(%r13,%rcx,8), %xmm10     # v_R
    movsd 24(%r13,%rcx,8), %xmm11     # w_R
    movsd 32(%r13,%rcx,8), %xmm12     # p_R
    movsd 40(%r13,%rcx,8), %xmm13     # gamma_R
    movsd 48(%r13,%rcx,8), %xmm14     # eps_R
    
    movsd (%rsp), %xmm15   # Load tiny
    
    # Check conditions: return zero flux if any invalid
    # Check: rho_L <= 0 or rho_L >= tau or p_L <= 0 or p_L >= tau or rho_R <= 0 or rho_R >= tau or p_R <= 0 or p_R >= tau
    
    xorpd %xmm0, %xmm0
    
    # Check rho_L > 0 and rho_L < tiny
    movsd %xmm1, %xmm0
    xorpd %xmm0, %xmm0
    cmpsd %xmm15, %xmm1, $1    # rho_L < tiny?
    movmskpd %xmm0, %eax
    cmpsd %xmm1, %xmm15, $1    # rho_L > tiny? (check if rho_L in (0,tiny))
    
    # Simpler check: if rho or p is in (0, tiny), set to zero
    movsd %xmm1, %xmm0
    xorpd %xmm0, %xmm0
    cmplesd %xmm1, %xmm0       # xmm0 = xmm1 <= 0?
    movmskpd %xmm0, %eax
    testq %rax, %rax
    jnz .write_zero_flux
    
    movsd %xmm1, %xmm0
    cmpltsd %xmm15, %xmm0      # xmm0 = xmm1 < tiny?
    movmskpd %xmm0, %eax
    testq %rax, %rax
    jnz .write_zero_flux
    
    movsd %xmm5, %xmm0
    cmplesd %xmm5, %xmm0       # xmm0 = xmm5 <= 0?
    movmskpd %xmm0, %eax
    testq %rax, %rax
    jnz .write_zero_flux
    
    movsd %xmm5, %xmm0
    cmpltsd %xmm15, %xmm0      # xmm0 = xmm5 < tiny?
    movmskpd %xmm0, %eax
    testq %rax, %rax
    jnz .write_zero_flux
    
    movsd %xmm8, %xmm0
    cmplesd %xmm8, %xmm0       # xmm0 = xmm8 <= 0?
    movmskpd %xmm0, %eax
    testq %rax, %rax
    jnz .write_zero_flux
    
    movsd %xmm8, %xmm0
    cmpltsd %xmm15, %xmm0      # xmm0 = xmm8 < tiny?
    movmskpd %xmm0, %eax
    testq %rax, %rax
    jnz .write_zero_flux
    
    movsd %xmm12, %xmm0
    cmplesd %xmm12, %xmm0      # xmm0 = xmm12 <= 0?
    movmskpd %xmm0, %eax
    testq %rax, %rax
    jnz .write_zero_flux
    
    movsd %xmm12, %xmm0
    cmpltsd %xmm15, %xmm0      # xmm0 = xmm12 < tiny?
    movmskpd %xmm0, %eax
    testq %rax, %rax
    jnz .write_zero_flux
    
    # TODO: Full HLLC/HLLE implementation
    # For now, write zero flux for all faces
    
.write_zero_flux:
    movq %r15, %rax
    imulq $5, %rax
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r11,%rax,8)
    movsd %xmm0, 8(%r11,%rax,8)
    movsd %xmm0, 16(%r11,%rax,8)
    movsd %xmm0, 24(%r11,%rax,8)
    movsd %xmm0, 32(%r11,%rax,8)
    
    incq %r15
    jmp .loop_faces
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    addq $256, %rsp
    popq %rbp
    retq
