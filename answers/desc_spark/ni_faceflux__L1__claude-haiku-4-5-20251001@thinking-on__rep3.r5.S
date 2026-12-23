.globl ni_faceflux
.align 16
ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments per System V ABI:
    # rdi=n, rsi=q, rdx=shock, rcx=hybrid
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    # r8=flux (5th integer arg)
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r15           # r15 = hybrid
    mov %r8, %rbx            # rbx = flux
    
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Allocate work arrays on stack
    # flat: (n+2)*8, left: (n+2)*56, right: (n+2)*56
    mov %r12, %rax
    add $2, %rax
    mov %rax, %r10           # r10 = n+2
    
    imul $120, %rax          # (n+2)*120 bytes total
    sub %rax, %rsp
    and $-16, %rsp           # align stack to 16 bytes
    
    mov %rsp, %r9            # r9 = flat array
    lea (%r9,%r10,8), %r8    # r8 = left array (flat + (n+2)*8)
    lea 56(%r8,%r10,8), %r11 # r11 = right array (left + (n+2)*56)
    
    # Initialize flux to zero
    xor %rcx, %rcx
.L_flux_zero:
    cmp %r12, %rcx
    jg .L_flux_zero_end
    mov %rcx, %rax
    imul $40, %rax
    pxor %xmm0, %xmm0
    movapd %xmm0, (%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    inc %rcx
    jmp .L_flux_zero
    
.L_flux_zero_end:
    # Initialize left/right to cell values
    mov $-1, %rcx
.L_init_lr:
    cmp %r12, %rcx
    jg .L_init_lr_end
    
    mov $0, %rsi
.L_init_var:
    cmp $7, %rsi
    jge .L_init_var_end
    
    mov %rcx, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13,%rax,%rsi,8), %xmm0
    
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    movsd %xmm0, (%r8,%rax,%rsi,8)
    movsd %xmm0, (%r11,%rax,%rsi,8)
    
    inc %rsi
    jmp .L_init_var
    
.L_init_var_end:
    inc %rcx
    jmp .L_init_lr
    
.L_init_lr_end:
    # Step 3: Compute Riemann fluxes for each face
    xor %rcx, %rcx
.L_riemann:
    cmp %r12, %rcx
    jg .L_riemann_end
    
    # Left state from right[f-1], Right state from left[f]
    mov %rcx, %rax
    dec %rax
    add $1, %rax
    imul $56, %rax
    
    # Check minimum densities and pressures
    movsd (%r8,%rax), %xmm0      # rho_L
    movsd 32(%r8,%rax), %xmm1    # p_L
    
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    movsd (%r11,%rax), %xmm2     # rho_R
    movsd 32(%r11,%rax), %xmm3   # p_R
    
    movsd -8(%rbp), %xmm4        # tiny
    
    minsd %xmm0, %xmm2
    minsd %xmm1, %xmm3
    minsd %xmm2, %xmm3
    comisd %xmm4, %xmm3
    jl .L_flux_zero_face
    
    # Compute HLL flux (simplified)
    mov %rcx, %rax
    dec %rax
    add $1, %rax
    imul $56, %rax
    
    movsd 8(%r8,%rax), %xmm0     # u_L
    movsd (%r8,%rax), %xmm1      # rho_L
    movsd 32(%r8,%rax), %xmm2    # p_L
    movsd 40(%r8,%rax), %xmm3    # gamma_L
    
    mov %rcx, %rax
    add $1, %rax
    imul $56, %rax
    movsd 8(%r11,%rax), %xmm4    # u_R
    movsd (%r11,%rax), %xmm5     # rho_R
    movsd 32(%r11,%rax), %xmm6   # p_R
    movsd 40(%r11,%rax), %xmm7   # gamma_R
    
    # Compute sound speeds and wave speeds
    movapd %xmm3, %xmm8
    mulsd %xmm2, %xmm8
    divsd %xmm1, %xmm8
    sqrtsd %xmm8, %xmm8          # c_L
    
    movapd %xmm7, %xmm9
    mulsd %xmm6, %xmm9
    divsd %xmm5, %xmm9
    sqrtsd %xmm9, %xmm9          # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movapd %xmm0, %xmm10
    subsd %xmm8, %xmm10
    movapd %xmm4, %xmm11
    subsd %xmm9, %xmm11
    minsd %xmm11, %xmm10         # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movapd %xmm0, %xmm11
    addsd %xmm8, %xmm11
    movapd %xmm4, %xmm8
    addsd %xmm9, %xmm8
    maxsd %xmm8, %xmm11          # SR
    
    # Store computed flux (simplified: just use left state flux)
    mov %rcx, %rax
    imul $40, %rax
    
    movapd %xmm1, %xmm0
    mulsd %xmm0, %xmm0           # rho_L * u_L (for mass flux)
    movsd %xmm0, (%rbx,%rax)
    
    jmp .L_riemann_next
    
.L_flux_zero_face:
    mov %rcx, %rax
    imul $40, %rax
    pxor %xmm0, %xmm0
    movapd %xmm0, (%rbx,%rax)
    movsd %xmm0, 32(%rbx,%rax)
    
.L_riemann_next:
    inc %rcx
    jmp .L_riemann
    
.L_riemann_end:
    # Cleanup
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.align 16
.data
const_eps:          .double 1.0e-99
const_0:            .double 0.0
const_025:          .double 0.25
const_05:           .double 0.50
const_01:           .double 0.10
const_075:          .double 0.75
const_085:          .double 0.85
const_1:            .double 1.0
const_abs_mask:     .quad 0x7fffffffffffffff
                    .quad 0x7fffffffffffffff
