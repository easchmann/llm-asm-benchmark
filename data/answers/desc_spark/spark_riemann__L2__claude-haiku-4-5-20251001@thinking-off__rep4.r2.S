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
    movq %r8, %rbx         # hybrid
    movsd %xmm0, -8(%rbp)  # Save tiny on stack
    movq %r9, %r11         # flux (7th argument on stack in System V AMD64 ABI)
    
    xorq %r15, %r15        # f = 0
    
.loop_faces:
    cmpq %r12, %r15
    jg .done
    
    # Calculate indices for left and right cells
    # Left cell: f-1, index in array is f-1+1 = f
    # Right cell: f, index in array is f+1
    
    movq %r15, %rax
    imulq $7, %rax         # Left state index (cell f-1, array index f)
    
    movq %r15, %rcx
    addq $1, %rcx
    imulq $7, %rcx         # Right state index (cell f, array index f+1)
    
    # Load left state from qp[7*f+v]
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
    
    movsd -8(%rbp), %xmm0  # Load tiny
    
    # Check if any value is invalid: 0 < rho < tiny or 0 < p < tiny
    # Check rho_L
    xorpd %xmm15, %xmm15
    ucomisd %xmm15, %xmm1           # Compare rho_L with 0
    jbe .write_zero_flux             # If rho_L <= 0, write zero
    
    ucomisd %xmm0, %xmm1             # Compare rho_L with tiny
    jb .write_zero_flux              # If rho_L < tiny, write zero
    
    # Check p_L
    ucomisd %xmm15, %xmm5           # Compare p_L with 0
    jbe .write_zero_flux             # If p_L <= 0, write zero
    
    ucomisd %xmm0, %xmm5             # Compare p_L with tiny
    jb .write_zero_flux              # If p_L < tiny, write zero
    
    # Check rho_R
    ucomisd %xmm15, %xmm8           # Compare rho_R with 0
    jbe .write_zero_flux             # If rho_R <= 0, write zero
    
    ucomisd %xmm0, %xmm8             # Compare rho_R with tiny
    jb .write_zero_flux              # If rho_R < tiny, write zero
    
    # Check p_R
    ucomisd %xmm15, %xmm12          # Compare p_R with 0
    jbe .write_zero_flux             # If p_R <= 0, write zero
    
    ucomisd %xmm0, %xmm12            # Compare p_R with tiny
    jb .write_zero_flux              # If p_R < tiny, write zero
    
    # Calculate sound speeds and wave speeds
    # a_L^2 = gamma_L * p_L / rho_L
    movsd %xmm6, %xmm15             # gamma_L
    mulsd %xmm5, %xmm15             # gamma_L * p_L
    divsd %xmm1, %xmm15             # a_L^2
    sqrtsd %xmm15, %xmm15           # c_L = sqrt(a_L^2)
    
    # a_R^2 = gamma_R * p_R / rho_R
    movsd %xmm13, %xmm11            # gamma_R
    mulsd %xmm12, %xmm11            # gamma_R * p_R
    divsd %xmm8, %xmm11             # a_R^2
    sqrtsd %xmm11, %xmm11           # c_R = sqrt(a_R^2)
    
    # S_L = min(u_L - c_L, u_R - c_R)
    movsd %xmm2, %xmm20             # u_L
    subsd %xmm15, %xmm20            # u_L - c_L
    
    movsd %xmm9, %xmm21             # u_R
    subsd %xmm11, %xmm21            # u_R - c_R
    
    movsd %xmm20, %xmm22
    cmpsd $1, %xmm21, %xmm22        # xmm22 = min(u_L - c_L, u_R - c_R)
    # Actually use conditional move or minsd if available
    # For simplicity, use comparison
    ucomisd %xmm21, %xmm20
    jbe .sl_is_left
    movsd %xmm21, %xmm20            # S_L = u_R - c_R
.sl_is_left:
    # S_L is now in xmm20
    
    # S_R = max(u_L + c_L, u_R + c_R)
    movsd %xmm2, %xmm22             # u_L
    addsd %xmm15, %xmm22            # u_L + c_L
    
    movsd %xmm9, %xmm23             # u_R
    addsd %xmm11, %xmm23            # u_R + c_R
    
    ucomisd %xmm23, %xmm22
    jae .sr_is_left
    movsd %xmm23, %xmm22            # S_R = u_R + c_R
.sr_is_left:
    # S_R is now in xmm22
    
    # Calculate E_L and E_R
    # E_s = (1/2) rho_s |u_s|^2 + eps_s
    movsd %xmm2, %xmm24             # u_L
    mulsd %xmm24, %xmm24            # u_L^2
    movsd %xmm3, %xmm25             # v_L
    mulsd %xmm25, %xmm25            # v_L^2
    addsd %xmm25, %xmm24            # u_L^2 + v_L^2
    movsd %xmm4, %xmm25             # w_L
    mulsd %xmm25, %xmm25            # w_L^2
    addsd %xmm25, %xmm24            # |u_L|^2
    
    mulsd %xmm1, %xmm24             # rho_L * |u_L|^2
    movsd $0.5, %xmm25
    mulsd %xmm25, %xmm24            # 0.5 * rho_L * |u_L|^2
    addsd %xmm7, %xmm24             # E_L
    
    movsd %xmm9, %xmm25             # u_R
    mulsd %xmm25, %xmm25            # u_R^2
    movsd %xmm10, %xmm26            # v_R
    mulsd %xmm26, %xmm26            # v_R^2
    addsd %xmm26, %xmm25            # u_R^2 + v_R^2
    movsd %xmm11, %xmm26            # w_R (wait, xmm11 is c_R, use xmm11 was overwritten)
    # Need to reload w_R
    movsd 24(%r13,%rcx,8), %xmm26   # w_R
    mulsd %xmm26, %xmm26            # w_R^2
    addsd %xmm26, %xmm25            # |u_R|^2
    
    mulsd %xmm8, %xmm25             # rho_R * |u_R|^2
    movsd $0.5, %xmm26
    mulsd %xmm26, %xmm25            # 0.5 * rho_R * |u_R|^2
    addsd %xmm14, %xmm25            # E_R
    
    # For now, write simplified flux (zero or basic calculation)
    # This is a stub - full HLLC/HLLE implementation needed
    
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
