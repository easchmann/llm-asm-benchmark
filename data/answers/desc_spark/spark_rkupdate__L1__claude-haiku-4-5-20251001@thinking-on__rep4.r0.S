.section .rodata
.align 8
const_0_5:
    .double 0.5
const_neg_one:
    .double -1.0

.text
.globl spark_rkupdate

spark_rkupdate:
    push rbp
    mov rbp, rsp
    sub rsp, 0x100
    
    push rbx
    push r12
    push r13
    push r14
    
    # Save FP arguments from xmm registers
    # Arguments in xmm0-xmm6: dt, dx, c1, c2, c3, smalldens, smalle
    movsd [rsp], xmm0      # dt
    movsd [rsp + 8], xmm1  # dx
    movsd [rsp + 16], xmm2 # c1
    movsd [rsp + 24], xmm3 # c2
    movsd [rsp + 32], xmm4 # c3
    movsd [rsp + 40], xmm5 # smalldens
    movsd [rsp + 48], xmm6 # smalle
    
    # Precompute -c3*dt/dx
    movsd xmm7, xmm0       # dt
    divsd xmm7, xmm1       # dt/dx
    movsd xmm8, [rip + const_neg_one]
    mulsd xmm7, xmm8       # -dt/dx
    mulsd xmm7, xmm4       # -c3*dt/dx
    movsd [rsp + 56], xmm7
    
    test rdi, rdi
    jz .Lend
    
    xor r12, r12
    movsd xmm10, [rip + const_0_5]
    
.Lloop:
    cmp r12, rdi
    jge .Lend
    
    # Compute offsets: i*48 for s0/s (6 doubles), i*40 for flux (5 doubles per face)
    mov rax, r12
    imul rax, 48
    mov rbx, r12
    imul rbx, 40
    
    # Load s0[i]: density, vx, vy, vz, E, (e not used)
    movsd xmm0, [rsi + rax]
    movsd xmm1, [rsi + rax + 8]
    movsd xmm2, [rsi + rax + 16]
    movsd xmm3, [rsi + rax + 24]
    movsd xmm4, [rsi + rax + 32]
    
    movsd [rsp + 64], xmm0  # rho0
    movsd [rsp + 72], xmm1  # vx0
    movsd [rsp + 80], xmm2  # vy0
    movsd [rsp + 88], xmm3  # vz0
    movsd [rsp + 96], xmm4  # E0
    
    # Load s[i]
    movsd xmm5, [rdx + rax]
    movsd xmm6, [rdx + rax + 8]
    movsd xmm7, [rdx + rax + 16]
    movsd xmm8, [rdx + rax + 24]
    movsd xmm9, [rdx + rax + 32]
    
    movsd [rsp + 104], xmm5 # rho
    movsd [rsp + 112], xmm6 # vx
    movsd [rsp + 120], xmm7 # vy
    movsd [rsp + 128], xmm8 # vz
    movsd [rsp + 136], xmm9 # E
    
    # Compute W[0] = c1*rho0 + c2*rho + (-c3*dt/dx)*(flux[i+1][0] - flux[i][0])
    movsd xmm0, [rsp + 64]     # rho0
    movsd xmm1, [rsp + 16]     # c1
    mulsd xmm0, xmm1
    movsd xmm1, [rsp + 104]    # rho
    movsd xmm2, [rsp + 24]     # c2
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd xmm1, [rcx + rbx + 40]   # flux[i+1][0]
    movsd xmm2, [rcx + rbx]        # flux[i][0]
    subsd xmm1, xmm2
    movsd xmm2, [rsp + 56]     # -c3*dt/dx
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd [rsp + 144], xmm0
    
    # Compute W[1] = c1*rho0*vx0 + c2*rho*vx + (-c3*dt/dx)*(flux[i+1][1] - flux[i][1])
    movsd xmm0, [rsp + 64]
    movsd xmm1, [rsp + 72]
    mulsd xmm0, xmm1
    movsd xmm1, [rsp + 16]
    mulsd xmm0, xmm1
    movsd xmm1, [rsp + 104]
    movsd xmm2, [rsp + 112]
    mulsd xmm1, xmm2
    movsd xmm2, [rsp + 24]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd xmm1, [rcx + rbx + 48]
    movsd xmm2, [rcx + rbx + 8]
    subsd xmm1, xmm2
    movsd xmm2, [rsp + 56]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd [rsp + 152], xmm0
    
    # Compute W[2]
    movsd xmm0, [rsp + 64]
    movsd xmm1, [rsp + 80]
    mulsd xmm0, xmm1
    movsd xmm1, [rsp + 16]
    mulsd xmm0, xmm1
    movsd xmm1, [rsp + 104]
    movsd xmm2, [rsp + 120]
    mulsd xmm1, xmm2
    movsd xmm2, [rsp + 24]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd xmm1, [rcx + rbx + 56]
    movsd xmm2, [rcx + rbx + 16]
    subsd xmm1, xmm2
    movsd xmm2, [rsp + 56]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd [rsp + 160], xmm0
    
    # Compute W[3]
    movsd xmm0, [rsp + 64]
    movsd xmm1, [rsp + 88]
    mulsd xmm0, xmm1
    movsd xmm1, [rsp + 16]
    mulsd xmm0, xmm1
    movsd xmm1, [rsp + 104]
    movsd xmm2, [rsp + 128]
    mulsd xmm1, xmm2
    movsd xmm2, [rsp + 24]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd xmm1, [rcx + rbx + 64]
    movsd xmm2, [rcx + rbx + 24]
    subsd xmm1, xmm2
    movsd xmm2, [rsp + 56]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd [rsp + 168], xmm0
    
    # Compute W[4]
    movsd xmm0, [rsp + 64]
    movsd xmm1, [rsp + 96]
    mulsd xmm0, xmm1
    movsd xmm1, [rsp + 16]
    mulsd xmm0, xmm1
    movsd xmm1, [rsp + 104]
    movsd xmm2, [rsp + 136]
    mulsd xmm1, xmm2
    movsd xmm2, [rsp + 24]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd xmm1, [rcx + rbx + 72]
    movsd xmm2, [rcx + rbx + 32]
    subsd xmm1, xmm2
    movsd xmm2, [rsp + 56]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    movsd [rsp + 176], xmm0
    
    # Compute rho' = max(W[0], smalldens)
    movsd xmm0, [rsp + 144]
    movsd xmm1, [rsp + 40]
    comisd xmm0, xmm1
    jg .Lrho_ok
    movsd xmm0, xmm1
.Lrho_ok:
    movsd xmm11, xmm0
    
    # Compute velocities: vx' = W[1]/rho', vy' = W[2]/rho', vz' = W[3]/rho'
    movsd xmm1, [rsp + 152]
    divsd xmm1, xmm11
    movsd xmm12, xmm1
    
    movsd xmm1, [rsp + 160]
    divsd xmm1, xmm11
    movsd xmm13, xmm1
    
    movsd xmm1, [rsp + 168]
    divsd xmm1, xmm11
    movsd xmm14, xmm1
    
    # Compute E' = max(W[4]/rho', smalle)
    movsd xmm1, [rsp + 176]
    divsd xmm1, xmm11
    movsd xmm2, [rsp + 48]
    comisd xmm1, xmm2
    jg .LE_ok
    movsd xmm1, xmm2
.LE_ok:
    movsd xmm15, xmm1
    
    # Compute internal energy e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    movsd xmm0, xmm12
    mulsd xmm0, xmm0
    movsd xmm1, xmm13
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    movsd xmm1, xmm14
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    mulsd xmm0, xmm10       # multiply by 0.5
    
    movsd xmm1, xmm15
    subsd xmm1, xmm0        # E' - kinetic energy
    
    movsd xmm2, [rsp + 48]
    comisd xmm1, xmm2
    jg .Le_ok
    movsd xmm1, xmm2
.Le_ok:
    movsd xmm9, xmm1
    
    # Store results back to s[i]
    movsd [rdx + rax], xmm11
    movsd [rdx + rax + 8], xmm12
    movsd [rdx + rax + 16], xmm13
    movsd [rdx + rax + 24], xmm14
    movsd [rdx + rax + 32], xmm15
    movsd [rdx + rax + 40], xmm9
    
    inc r12
    jmp .Lloop
    
.Lend:
    pop r14
    pop r13
    pop r12
    pop rbx
    add rsp, 0x100
    pop rbp
    ret
