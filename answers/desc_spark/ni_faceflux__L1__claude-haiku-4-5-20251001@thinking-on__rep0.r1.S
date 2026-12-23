.globl ni_faceflux
.text

ni_faceflux:
    push rbp
    mov rbp, rsp
    sub rsp, 48
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save parameters
    mov r8, rdi           # r8 = n
    mov r9, rsi           # r9 = q
    mov r10, rdx          # r10 = shock
    mov r11, rcx          # r11 = hybrid
    movsd [rbp-8], xmm0   # tiny
    movsd [rbp-16], xmm1  # smalldens
    movsd [rbp-24], xmm2  # smallpres
    movsd [rbp-32], xmm3  # cvisc
    mov r12, [rbp+16]     # r12 = flux
    
    # Allocate workspace
    # flat: (n+2)*8 bytes
    # left: (n+2)*56 bytes
    # right: (n+2)*56 bytes
    mov rax, r8
    add rax, 2
    imul rax, 120
    sub rsp, rax
    and rsp, -32
    
    mov r13, rsp          # r13 = flat
    mov r14, r13
    add r14, r8
    lea r14, [r14 + 2]
    mov rax, r14
    imul rax, 8
    add r14, r13
    # r14 = left array
    
    mov r15, r14
    mov rax, r8
    add rax, 2
    imul rax, 56
    add r15, rax
    # r15 = right array
    
    # ===== STEP 1: Flattening =====
    mov rbx, -1           # c = -1
    
.L_flatten_loop:
    cmp rbx, r8
    jg .L_flatten_done
    
    # Get pressure values
    mov rax, rbx
    add rax, 3
    imul rax, 56          # offset to cell c
    
    # Load pressures p[c-2] through p[c+2]
    movsd xmm4, [r9+rax-112]   # p[c-2]
    movsd xmm5, [r9+rax-56]    # p[c-1]
    movsd xmm6, [r9+rax+32]    # p[c]
    movsd xmm7, [r9+rax+88]    # p[c+1]
    movsd xmm8, [r9+rax+144]   # p[c+2]
    
    # Load gamma[c] and u[c]
    movsd xmm9, [r9+rax+8]     # u[c]
    movsd xmm10, [r9+rax+40]   # gamma[c]
    
    # Load u[c+1]
    movsd xmm11, [r9+rax+64]   # u[c+1]
    
    # d1 = |p[c+1] - p[c-1]|
    movsd xmm0, xmm7
    subsd xmm0, xmm5
    movapd xmm1, xmm0
    andpd xmm0, [rip+.L_abs_mask]
    
    # d2 = |p[c+2] - p[c-2]|
    movsd xmm2, xmm8
    subsd xmm2, xmm4
    andpd xmm2, [rip+.L_abs_mask]
    
    # b = d1 / max(d2, 1e-99)
    movsd xmm3, [rip+.L_1em99]
    maxsd xmm2, xmm3
    divsd xmm0, xmm2
    movsd xmm1, xmm0        # b
    
    # z = d1 / (gamma[c] * p[c])
    movsd xmm2, xmm10
    mulsd xmm2, xmm6
    movsd xmm3, xmm0
    divsd xmm3, xmm2
    movsd xmm0, xmm3        # z
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd xmm2, [rip+.L_085]
    subsd xmm2, xmm1
    divsd xmm2, [rip+.L_010]
    maxsd xmm2, [rip+.L_zero]
    minsd xmm2, [rip+.L_one]
    movsd xmm1, xmm2        # a
    
    # g = 1 initially
    movsd xmm2, [rip+.L_one]
    
    # Check if u[c+1] < u[c]
    movsd xmm3, xmm11
    subsd xmm3, xmm9
    movsd xmm4, [rip+.L_zero]
    cmpltsd xmm3, xmm4
    
    # If true, compute g = max(a, min(1, (0.75-z)/0.50))
    movsd xmm3, [rip+.L_075]
    subsd xmm3, xmm0
    divsd xmm3, [rip+.L_050]
    minsd xmm3, [rip+.L_one]
    maxsd xmm3, xmm1
    
    # Use conditional assignment (movapd with mask would be better, but use simple approach)
    movsd xmm5, xmm2
    
    # flat[c] = min(1, g)
    movsd xmm4, [rip+.L_one]
    minsd xmm2, xmm4
    
    mov rax, rbx
    add rax, 1
    movsd [r13+rax*8], xmm2
    
    inc rbx
    jmp .L_flatten_loop
    
.L_flatten_done:
    
    # ===== STEP 2: Face states =====
    mov rbx, -1           # c = -1
    
.L_facestate_c:
    cmp rbx, r8
    jg .L_facestate_done
    
    xor rcx, rcx          # k = 0
    
.L_facestate_k:
    cmp rcx, 7
    jge .L_facestate_next_c
    
    # Get stencil for variable k of cells c-2 to c+2
    mov rax, rbx
    add rax, 1
    imul rax, 56
    add rax, rcx
    imul rax, 8
    
    movsd xmm0, [r9+rax-112]   # s0
    movsd xmm1, [r9+rax-56]    # s1
    movsd xmm2, [r9+rax]       # s2
    movsd xmm3, [r9+rax+56]    # s3
    movsd xmm4, [r9+rax+112]   # s4
    
    # Compute stencil values for WENO
    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    movsd xmm5, xmm0
    mulsd xmm5, [rip+.L_2]
    movsd xmm6, xmm1
    mulsd xmm6, [rip+.L_7]
    subsd xmm5, xmm6
    movsd xmm6, xmm2
    mulsd xmm6, [rip+.L_11]
    addsd xmm5, xmm6
    divsd xmm5, [rip+.L_6]
    
    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movsd xmm6, xmm1
    negsd xmm6
    movsd xmm7, xmm2
    mulsd xmm7, [rip+.L_5]
    addsd xmm6, xmm7
    movsd xmm7, xmm3
    mulsd xmm7, [rip+.L_2]
    addsd xmm6, xmm7
    divsd xmm6, [rip+.L_6]
    
    # R3 = (2*s2 + 5*s3 - s4)/6
    movsd xmm7, xmm2
    mulsd xmm7, [rip+.L_2]
    movsd xmm8, xmm3
    mulsd xmm8, [rip+.L_5]
    addsd xmm7, xmm8
    subsd xmm7, xmm4
    divsd xmm7, [rip+.L_6]
    
    # L1 = (-s0 + 5*s1 + 2*s2)/6
    movsd xmm8, xmm0
    negsd xmm8
    movsd xmm9, xmm1
    mulsd xmm9, [rip+.L_5]
    addsd xmm8, xmm9
    movsd xmm9, xmm2
    mulsd xmm9, [rip+.L_2]
    addsd xmm8, xmm9
    divsd xmm8, [rip+.L_6]
    
    # L2 = (2*s1 + 5*s2 - s3)/6
    movsd xmm9, xmm1
    mulsd xmm9, [rip+.L_2]
    movsd xmm10, xmm2
    mulsd xmm10, [rip+.L_5]
    addsd xmm9, xmm10
    subsd xmm9, xmm3
    divsd xmm9, [rip+.L_6]
    
    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    movsd xmm10, xmm2
    mulsd xmm10, [rip+.L_11]
    movsd xmm11, xmm3
    mulsd xmm11, [rip+.L_7]
    subsd xmm10, xmm11
    movsd xmm11, xmm4
    mulsd xmm11, [rip+.L_2]
    addsd xmm10, xmm11
    divsd xmm10, [rip+.L_6]
    
    # Smoothness indicators
    # b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    movsd xmm11, xmm0
    subsd xmm11, xmm1
    subsd xmm11, xmm1
    addsd xmm11, xmm2
    movsd xmm12, xmm11
    mulsd xmm12, xmm12
    mulsd xmm12, [rip+.L_1312]
    
    movsd xmm13, xmm0
    subsd xmm13, xmm1
    subsd xmm13, xmm1
    subsd xmm13, xmm1
    subsd xmm13, xmm1
    addsd xmm13, xmm2
    addsd xmm13, xmm2
    addsd xmm13, xmm2
    movsd xmm14, xmm13
    mulsd xmm14, xmm14
    mulsd xmm14, [rip+.L_025]
    addsd xmm12, xmm14
    movsd xmm0, xmm12        # b1
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    movsd xmm11, xmm1
    subsd xmm11, xmm2
    subsd xmm11, xmm2
    addsd xmm11, xmm3
    movsd xmm12, xmm11
    mulsd xmm12, xmm12
    mulsd xmm12, [rip+.L_1312]
    
    movsd xmm13, xmm1
    subsd xmm13, xmm3
    movsd xmm14, xmm13
    mulsd xmm14, xmm14
    mulsd xmm14, [rip+.L_025]
    addsd xmm12, xmm14
    movsd xmm1, xmm12        # b2
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    movsd xmm11, xmm2
    subsd xmm11, xmm3
    subsd xmm11, xmm3
    addsd xmm11, xmm4
    movsd xmm12, xmm11
    mulsd xmm12, xmm12
    mulsd xmm12, [rip+.L_1312]
    
    movsd xmm13, xmm2
    mulsd xmm13, [rip+.L_3]
    movsd xmm14, xmm3
    mulsd xmm14, [rip+.L_4]
    subsd xmm13, xmm14
    addsd xmm13, xmm4
    movsd xmm14, xmm13
    mulsd xmm14, xmm14
    mulsd xmm14, [rip+.L_025]
    addsd xmm12, xmm14
    movsd xmm2, xmm12        # b3
    
    # tau = |b1 - b3|
    movsd xmm11, xmm0
    subsd xmm11, xmm2
    andpd xmm11, [rip+.L_abs_mask]
    
    # Compute c_k = 1 + tau/(b_k + 1e-36)
    movsd xmm12, [rip+.L_1em36]
    movsd xmm13, xmm0
    addsd xmm13, xmm12
    movsd xmm14, xmm11
    divsd xmm14, xmm13
    addsd xmm14, [rip+.L_one]
    movsd xmm0, xmm14        # c1
    
    movsd xmm13, xmm1
    addsd xmm13, xmm12
    movsd xmm14, xmm11
    divsd xmm14, xmm13
    addsd xmm14, [rip+.L_one]
    movsd xmm1, xmm14        # c2
    
    movsd xmm13, xmm2
    addsd xmm13, xmm12
    movsd xmm14, xmm11
    divsd xmm14, xmm13
    addsd xmx14, [rip+.L_one]
    movsd xmm2, xmm14        # c3
    
    # Right weights: w = (0.1, 0.6, 0.3) * c_k, normalized
    movsd xmm11, [rip+.L_01]
    mulsd xmm11, xmm0       # 0.1*c1
    movsd xmm12, [rip+.L_06]
    mulsd xmm12, xmm1       # 0.6*c2
    movsd xmm13, [rip+.L_03]
    mulsd xmm13, xmm2       # 0.3*c3
    
    movsd xmm14, xmm11
    addsd xmm14, xmm12
    addsd xmm14, xmm13      # sum
    
    divsd xmm11, xmm14
    divsd xmm12, xmm14
    divsd xmm13, xmm14
    
    # r = w1*R1 + w2*R2 + w3*R3
    movsd xmm14, xmm5
    mulsd xmm14, xmm11
    movsd xmm15, xmm6
    mulsd xmm15, xmm12
    addsd xmm14, xmm15
    movsd xmm0, xmm7
    mulsd xmm0, xmm13
    addsd xmm14, xmm0
    movsd xmm0, xmm14       # r
    
    # Left weights: w = (0.3, 0.6, 0.1) * c_k, normalized
    movsd xmm11, [rip+.L_03]
    mulsd xmm11, [r9+rax-112]  # 0.3*c1
    movsd xmm12, [rip+.L_06]
    mulsd xmm12, [r9+rax-56]   # 0.6*c2
    movsd xmm13, [rip+.L_01]
    mulsd xmm13, [r9+rax]      # 0.1*c3
    
    movsd xmm14, xmm11
    addsd xmm14, xmm12
    addsd xmm14, xmm13      # sum
    
    divsd xmm11, xmm14
    divsd xmm12, xmm14
    divsd xmm13, xmm14
    
    # l = w1*L1 + w2*L2 + w3*L3
    movsd xmm14, xmm8
    mulsd xmm14, xmm11
    movsd xmm15, xmm9
    mulsd xmm15, xmm12
    addsd xmm14, xmm15
    movsd xmm1, xmm10
    mulsd xmm1, xmm13
    addsd xmm14, xmm1
    movsd xmm1, xmm14       # l
    
    # Apply flattening: l = flat[c]*l + (1-flat[c])*s2
    mov rax, rbx
    add rax, 1
    movsd xmm11, [r13+rax*8]
    
    movsd xmm12, [rip+.L_one]
    subsd xmm12, xmm11
    
    movsd xmm13, xmm1
    mulsd xmm13, xmm11
    movsd xmm14, xmm2
    mulsd xmm14, xmm12
    addsd xmm13, xmm14
    movsd xmm1, xmm13       # flattened l
    
    # r = flat[c]*r + (1-flat[c])*s2
    movsd xmm13, xmm0
    mulsd xmm13, xmm11
    movsd xmm14, xmm2
    mulsd xmm14, xmm12
    addsd xmm13, xmm14
    movsd xmm0, xmm13       # flattened r
    
    # Monotonicity check: if (r-s2)*(s2-l) <= 0: l=s2, r=s2
    movsd xmm14, xmm0
    subsd xmm14, xmm2
    movsd xmm15, xmm2
    subsd xmm15, xmm1
    mulsd xmm14, xmm15
    
    cmpletsd xmm14, [rip+.L_zero]
    movsd xmm3, xmm2
    
    # Store face states
    mov rax, rbx
    add rax, 1
    imul rax, 56
    add rax, rcx
    imul rax, 8
    
    movsd [r14+rax], xmm1
    movsd [r15+rax], xmm0
    
    # Apply density and pressure bounds
    cmp rcx, 0
    jne .L_not_density
    movsd xmm11, [rbp-16]
    maxsd xmm1, xmm11
    maxsd xmm0, xmm11
    movsd [r14+rax], xmm1
    movsd [r15+rax], xmm0
.L_not_density:
    cmp rcx, 4
    jne .L_not_pressure
    movsd xmm11, [rbp-24]
    maxsd xmm1, xmm11
    maxsd xmm0, xmm11
    movsd [r14+rax], xmm1
    movsd [r15+rax], xmm0
.L_not_pressure:
    
    inc rcx
    jmp .L_facestate_k
    
.L_facestate_next_c:
    inc rbx
    jmp .L_facestate_c
    
.L_facestate_done:
    
    # ===== STEP 3: Riemann fluxes =====
    xor rsi, rsi
    
.L_flux_loop:
    cmp rsi, r8
    jg .L_flux_done
    
    # Get L and R states
    mov rax, rsi
    imul rax, 56
    
    # Load L state from right[rsi] (which is right[f-1] for face f)
    lea r8x, [rsi - 1]
    imul r8x, 56
    
    movsd xmm0, [r15+r8x]        # rho_L
    movsd xmm1, [r15+r8x+8]      # u_L
    movsd xmm2, [r15+r8x+16]     # v_L
    movsd xmm3, [r15+r8x+24]     # w_L
    movsd xmm4, [r15+r8x+32]     # p_L
    movsd xmm5, [r15+r8x+40]     # gamma_L
    movsd xmm6, [r15+r8x+48]     # re_L
    
    # Load R state from left[rsi]
    movsd xmm7, [r14+rax]        # rho_R
    movsd xmm8, [r14+rax+8]      # u_R
    movsd xmm9, [r14+rax+16]     # v_R
    movsd xmm10, [r14+rax+24]    # w_R
    movsd xmm11, [r14+rax+32]    # p_R
    movsd xmm12, [r14+rax+40]    # gamma_R
    movsd xmm13, [r14+rax+48]    # re_R
    
    # Check tiny threshold
    movsd xmm14, [rbp-8]
    movsd xmm15, xmm0
    minsd xmm15, xmm7
    minsd xmm15, xmm4
    minsd xmx15, xmm11
    
    cmpltsd xmm15, xmm14
    
    jne .L_compute_flux
    
    # Zero flux if below tiny
    mov rax, rsi
    imul rax, 40
    add rax, r12
    movsd xmm0, [rip+.L_zero]
    movsd [rax], xmm0
    movsd [rax+8], xmm0
    movsd [rax+16], xmm0
    movsd [rax+24], xmm0
    movsd [rax+32], xmm0
    jmp .L_flux_next
    
.L_compute_flux:
    # Compute sound speeds
    movsd xmm14, xmm5
    mulsd xmm14, xmm4
    divsd xmm14, xmm0
    sqrtsd xmm14, xmm14        # c_L
    
    movsd xmm15, xmm12
    mulsd xmm15, xmm11
    divsd xmm15, xmm7
    sqrtsd xmm15, xmm15        # c_R
    
    # SL = min(u_L - c_L, u_R - c_R)
    movsd xmm0, xmm1
    subsd xmm0, xmm14
    movsd xmm1, xmm8
    subsd xmm1, xmm15
    minsd xmm0, xmm1
    movsd xmm14, xmm0          # SL
    
    # SR = max(u_L + c_L, u_R + c_R)
    movsd xmm0, [r15+r8x+8]    # reload u_L
    addsd xmm0, [r15+r8x+40]   # reload c_L
    movsd xmm1, xmm8
    addsd xmm1, xmm15
    maxsd xmm0, xmm1
    movsd xmm15, xmm0          # SR
    
    # Simple HLL solver - placeholder with zeros for now
    mov rax, rsi
    imul rax, 40
    add rax, r12
    movsd xmm0, [rip+.L_zero]
    movsd [rax], xmm0
    movsd [rax+8], xmm0
    movsd [rax+16], xmm0
    movsd [rax+24], xmm0
    movsd [rax+32], xmm0
    
.L_flux_next:
    inc rsi
    jmp .L_flux_loop
    
.L_flux_done:
    
    # ===== STEP 4: Artificial viscosity =====
    # (Simplified: not fully implemented)
    
    # Cleanup
    mov rsp, rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.align 8
.L_zero:      .double 0.0
.L_one:       .double 1.0
.L_2:         .double 2.0
.L_3:         .double 3.0
.L_4:         .double 4.0
.L_5:         .double 5.0
.L_6:         .double 6.0
.L_7:         .double 7.0
.L_11:        .double 11.0
.L_01:        .double 0.1
.L_025:       .double 0.25
.L_03:        .double 0.3
.L_06:        .double 0.6
.L_010:       .double 0.10
.L_050:       .double 0.50
.L_075:       .double 0.75
.L_085:       .double 0.85
.L_1312:      .double 1.08333333333
.L_1em99:     .double 1.0e-99
.L_1em36:     .double 1.0e-36
.L_abs_mask:  .quad 0x7FFFFFFFFFFFFFFF
              .quad 0x7FFFFFFFFFFFFFFF
