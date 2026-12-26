.text
.globl spark_rkupdate

spark_rkupdate:
    pushq %rbp
    movq %rsp, %rbp
    subq $0xc0, %rsp
    
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1
    # xmm3 = c2
    # xmm4 = c3
    # xmm5 = smalldens
    # xmm6 = smalle
    
    # Precompute theta = c3 * dt
    movapd %xmm0, %xmm7
    mulsd %xmm4, %xmm7        # xmm7 = theta
    
    # Precompute 1/dx
    movsd .const_one(%rip), %xmm8
    divsd %xmm1, %xmm8        # xmm8 = 1/dx
    
    xorq %r8, %r8              # i = 0
    
.loop_i:
    cmpq %rdi, %r8
    jge .done
    
    # Compute array offsets
    movq %r8, %r9
    imulq $48, %r9             # r9 = i * 6 * 8 (offset in s0/s)
    movq %r8, %r10
    imulq $40, %r10            # r10 = i * 5 * 8 (offset in flux face i)
    movq %r10, %r11
    addq $40, %r11             # r11 = (i+1) * 5 * 8 (offset in flux face i+1)
    
    # Load s0[6*i + ...]
    movsd (%rsi, %r9), %xmm9    # rho^0
    movsd 8(%rsi, %r9), %xmm10 # vx^0
    movsd 16(%rsi, %r9), %xmm11 # vy^0
    movsd 24(%rsi, %r9), %xmm12 # vz^0
    movsd 32(%rsi, %r9), %xmm13 # q^0
    
    # Form U^0: conservative variables
    movapd %xmm9, %xmm14
    movapd %xmm10, %xmm15
    mulsd %xmm9, %xmm15       # rho*vx
    movsd %xmm15, -16(%rbp)
    
    movapd %xmm11, %xmm15
    mulsd %xmm9, %xmm15       # rho*vy
    movsd %xmm15, -24(%rbp)
    
    movapd %xmm12, %xmm15
    mulsd %xmm9, %xmm15       # rho*vz
    movsd %xmm15, -32(%rbp)
    
    movapd %xmm13, %xmm15
    mulsd %xmm9, %xmm15       # E^0 = q * rho
    movsd %xmm15, -40(%rbp)
    
    # Save rho^0
    movsd %xmm14, -8(%rbp)
    
    # Load s[6*i + ...]
    movsd (%rdx, %r9), %xmm9
    movsd 8(%rdx, %r9), %xmm10
    movsd 16(%rdx, %r9), %xmm11
    movsd 24(%rdx, %r9), %xmm12
    movsd 32(%rdx, %r9), %xmm13
    
    # Form U^s
    movapd %xmm9, %xmm14
    movapd %xmm10, %xmm15
    mulsd %xmm9, %xmm15
    movsd %xmm15, -56(%rbp)
    
    movapd %xmm11, %xmm15
    mulsd %xmm9, %xmm15
    movsd %xmm15, -64(%rbp)
    
    movapd %xmm12, %xmm15
    mulsd %xmm9, %xmm15
    movsd %xmm15, -72(%rbp)
    
    movapd %xmm13, %xmm15
    mulsd %xmm9, %xmm15
    movsd %xmm15, -80(%rbp)
    
    movsd %xmm14, -48(%rbp)
    
    # Component 0: rho
    movsd -8(%rbp), %xmm9
    mulsd %xmm2, %xmm9
    movsd -48(%rbp), %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9
    
    movsd (%rcx, %r11), %xmm10
    subsd (%rcx, %r10), %xmm10
    mulsd %xmm8, %xmm10
    mulsd %xmm7, %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm9, -120(%rbp)
    
    # Component 1: rho*u_x
    movsd -16(%rbp), %xmm9
    mulsd %xmm2, %xmm9
    movsd -56(%rbp), %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9
    
    movsd 8(%rcx, %r11), %xmm10
    subsd 8(%rcx, %r10), %xmm10
    mulsd %xmm8, %xmm10
    mulsd %xmm7, %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm9, -128(%rbp)
    
    # Component 2: rho*u_y
    movsd -24(%rbp), %xmm9
    mulsd %xmm2, %xmm9
    movsd -64(%rbp), %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9
    
    movsd 16(%rcx, %r11), %xmm10
    subsd 16(%rcx, %r10), %xmm10
    mulsd %xmm8, %xmm10
    mulsd %xmm7, %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm9, -136(%rbp)
    
    # Component 3: rho*u_z
    movsd -32(%rbp), %xmm9
    mulsd %xmm2, %xmm9
    movsd -72(%rbp), %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9
    
    movsd 24(%rcx, %r11), %xmm10
    subsd 24(%rcx, %r10), %xmm10
    mulsd %xmm8, %xmm10
    mulsd %xmm7, %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm9, -144(%rbp)
    
    # Component 4: E
    movsd -40(%rbp), %xmm9
    mulsd %xmm2, %xmm9
    movsd -80(%rbp), %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9
    
    movsd 32(%rcx, %r11), %xmm10
    subsd 32(%rcx, %r10), %xmm10
    mulsd %xmm8, %xmm10
    mulsd %xmm7, %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm9, -152(%rbp)
    
    # Extract primitives from U~
    movsd -120(%rbp), %xmm9
    movsd -128(%rbp), %xmm10
    movsd -136(%rbp), %xmm11
    movsd -144(%rbp), %xmm12
    movsd -152(%rbp), %xmm13
    
    # rho+ = max(rho~, smalldens)
    maxsd %xmm5, %xmm9
    movsd %xmm9, -160(%rbp)
    
    # u+ = m~ / rho+
    movsd %xmm10, %xmm14
    divsd %xmm9, %xmm14
    movsd %xmm11, %xmm15
    divsd %xmm9, %xmm15
    movsd %xmm15, -168(%rbp)
    
    movsd %xmm12, %xmm15
    divsd %xmm9, %xmm15
    movsd %xmm15, -176(%rbp)
    
    # q+ = max(smalle, E~ / rho+)
    movsd %xmm13, %xmm15
    divsd %xmm9, %xmm15
    maxsd %xmm6, %xmm15
    movsd %xmm15, -184(%rbp)
    
    # k+ = 0.5 * (u+_x^2 + u+_y^2 + u+_z^2)
    movsd %xmm14, %xmm10
    mulsd %xmm10, %xmm10
    movsd -168(%rbp), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    movsd -176(%rbp), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    mulsd .const_half(%rip), %xmm10
    
    # e+ = max(smalle, q+ - k+)
    movsd -184(%rbp), %xmm11
    subsd %xmm10, %xmm11
    maxsd %xmm6, %xmm11
    
    # Store updated cell
    movsd -160(%rbp), %xmm9
    movsd %xmm9, (%rdx, %r9)
    movsd %xmm14, 8(%rdx, %r9)
    movsd -168(%rbp), %xmm15
    movsd %xmm15, 16(%rdx, %r9)
    movsd -176(%rbp), %xmm15
    movsd %xmm15, 24(%rdx, %r9)
    movsd -184(%rbp), %xmm15
    movsd %xmm15, 32(%rdx, %r9)
    movsd %xmm11, 40(%rdx, %r9)
    
    incq %r8
    jmp .loop_i
    
.done:
    addq $0xc0, %rsp
    popq %rbp
    ret

.section .rodata
.align 8
.const_one:
    .double 1.0
.const_half:
    .double 0.5
