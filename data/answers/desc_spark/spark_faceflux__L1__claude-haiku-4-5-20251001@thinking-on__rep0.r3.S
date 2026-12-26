.section .rodata
.align 8
const_1e99:    .double 1e-99
const_1e36:    .double 1e-36
const_085:     .double 0.85
const_075:     .double 0.75
const_025:     .double 0.25
const_010:     .double 0.10
const_050:     .double 0.50
const_one:     .double 1.0
const_zero:    .double 0.0
const_half:    .double 0.5

.text
.globl spark_faceflux
spark_faceflux:
    push rbp
    mov %rsp, %rbp
    sub $512, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux
    mov %rdi, %r8           # n
    mov %rsi, %r9           # q
    mov %rdx, %r10          # shock
    mov %rcx, %r11          # hybrid
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    mov %r8, %r12           # flux (from arg position)
    
    # Allocate flat array (n+2)*8 bytes
    mov %r8, %rax
    add $2, %rax
    imul $8, %rax
    sub %rax, %rsp
    mov %rsp, %r13          # flat
    
    # Allocate left array (n+2)*56 bytes
    mov %r8, %rax
    add $2, %rax
    imul $56, %rax
    sub %rax, %rsp
    mov %rsp, %r14          # left
    
    # Allocate right array (n+2)*56 bytes
    mov %r8, %rax
    add $2, %rax
    imul $56, %rax
    sub %rax, %rsp
    mov %rsp, %r15          # right
    
    # Step 1: Calculate flattening coefficients
    mov $-1, %rcx           # c = -1
.L_flat_loop:
    cmp %r8, %rcx
    jg .L_flat_done
    
    movsd const_one(%rip), %xmm4   # m = 1.0
    mov $-1, %rsi           # j offset
    
.L_flat_j_loop:
    cmp $2, %rsi
    jg .L_flat_j_done
    
    mov %rcx, %rdx
    add %rsi, %rdx          # j = c + offset
    mov %rdx, %rax
    add $4, %rax            # cell index
    
    # Load pressures
    mov %rax, %rbx
    sub $2, %rbx
    movsd 32(%r9,%rbx,8), %xmm0   # p[j-2]
    
    mov %rax, %rbx
    sub $1, %rbx
    movsd 32(%r9,%rbx,8), %xmm1   # p[j-1]
    
    movsd 32(%r9,%rax,8), %xmm2   # p[j]
    
    mov %rax, %rbx
    add $1, %rbx
    movsd 32(%r9,%rbx,8), %xmm3   # p[j+1]
    
    mov %rax, %rbx
    add $2, %rbx
    movsd 32(%r9,%rbx,8), %xmm5   # p[j+2]
    
    # Load velocities and gamma
    mov %rax, %rbx
    sub $1, %rbx
    movsd 8(%r9,%rbx,8), %xmm6    # u[j-1]
    
    mov %rax, %rbx
    add $1, %rbx
    movsd 8(%r9,%rbx,8), %xmm7    # u[j+1]
    
    movsd 40(%r9,%rax,8), %xmm8   # gamma[j]
    
    # d1 = |p[j+1] - p[j-1]|
    movsd %xmm3, %xmm9
    subsd %xmm1, %xmm9
    xorpd %xmm14, %xmm14
    subsd %xmm9, %xmm14
    maxsd %xmm14, %xmm9
    
    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm5, %xmm10
    subsd %xmm0, %xmm10
    xorpd %xmm14, %xmm14
    subsd %xmm10, %xmm14
    maxsd %xmm14, %xmm10
    
    # beta = d1 / max(d2, 1e-99)
    movsd const_1e99(%rip), %xmm11
    maxsd %xmm11, %xmm10
    movsd %xmm9, %xmm11
    divsd %xmm10, %xmm11
    
    # z = d1 / (gamma[j] * p[j])
    movsd %xmm8, %xmm12
    mulsd %xmm2, %xmm12
    movsd %xmm9, %xmm0
    divsd %xmm12, %xmm0
    
    # g = max(0, min(1, (0.85-beta)/0.10))
    movsd const_085(%rip), %xmm12
    subsd %xmm11, %xmm12
    movsd const_010(%rip), %xmm13
    divsd %xmm13, %xmm12
    movsd const_one(%rip), %xmm13
    minsd %xmm13, %xmm12
    xorpd %xmm13, %xmm13
    maxsd %xmm13, %xmm12
    
    # Check if u[j+1] < u[j-1]
    ucomisd %xmm6, %xmm7
    jae .L_skip_shock_check
    
    # g = max(g, min(1, (0.75-z)/0.50))
    movsd const_075(%rip), %xmm13
    subsd %xmm0, %xmm13
    movsd const_050(%rip), %xmm14
    divsd %xmm14, %xmm13
    movsd const_one(%rip), %xmm14
    minsd %xmm14, %xmm13
    xorpd %xmm14, %xmm14
    maxsd %xmm14, %xmm13
    maxsd %xmm13, %xmm12
    
.L_skip_shock_check:
    minsd %xmm12, %xmm4
    
    inc %rsi
    jmp .L_flat_j_loop
    
.L_flat_j_done:
    mov %rcx, %rax
    add $1, %rax
    movsd %xmm4, (%r13,%rax,8)
    
    inc %rcx
    jmp .L_flat_loop
    
.L_flat_done:
    
    # Step 2: Face states (simplified - use central value)
    mov $-1, %rcx
.L_face_init:
    cmp %r8, %rcx
    jg .L_face_init_done
    
    xor %rsi, %rsi
.L_face_var:
    cmp $7, %rsi
    jge .L_face_var_done
    
    mov %rcx, %rax
    add $4, %rax
    movsd (%r9,%rax,8), %xmm0
    
    mov %rcx, %rax
    add $1, %rax
    movsd %xmm0, (%r14,%rax,8)
    movsd %xmm0, (%r15,%rax,8)
    
    mov %rsi, %rax
    imul $8, %rax
    mov %rcx, %rbx
    add $4, %rbx
    movsd (%r9,%rbx,8), %xmm0
    
    mov %rcx, %rbx
    add $1, %rbx
    movsd %xmm0, (%r14,%rbx,8)
    movsd %xmm0, (%r15,%rbx,8)
    
    inc %rsi
    jmp .L_face_var
    
.L_face_var_done:
    inc %rcx
    jmp .L_face_init
    
.L_face_init_done:
    
    # Bounds enforcement on left/right
    mov $-1, %rcx
.L_bounds_loop:
    cmp %r8, %rcx
    jg .L_bounds_done
    
    mov %rcx, %rax
    add $1, %rax
    
    # left rho
    movsd (%r14,%rax,8), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r14,%rax,8)
    
    # left p
    movsd 32(%r14,%rax,8), %xmm0
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%r14,%rax,8)
    
    # right rho
    movsd (%r15,%rax,8), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%r15,%rax,8)
    
    # right p
    movsd 32(%r15,%rax,8), %xmm0
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%r15,%rax,8)
    
    inc %rcx
    jmp .L_bounds_loop
    
.L_bounds_done:
    
    # Step 3-4: Compute fluxes
    xor %rcx, %rcx
.L_flux_loop:
    cmp %r8, %rcx
    jg .L_flux_done
    
    mov %rcx, %rax
    imul $40, %rax
    
    # Load left state (right[f-1])
    mov %rcx, %rbx
    add $1, %rbx
    movsd (%r15,%rbx,8), %xmm0     # rho_L
    movsd 8(%r15,%rbx,8), %xmm1    # u_L
    movsd 16(%r15,%rbx,8), %xmm2   # v_L
    movsd 24(%r15,%rbx,8), %xmm3   # w_L
    movsd 32(%r15,%rbx,8), %xmm4   # p_L
    movsd 40(%r15,%rbx,8), %xmm5   # gamma_L
    movsd 48(%r15,%rbx,8), %xmm6   # re_L
    
    # Compute flux[f]: mass flux = rho_L * u_L
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    movsd %xmm14, (%r12,%rax,1)
    
    # x-momentum: rho_L * u_L^2 + p_L
    movsd %xmm0, %xmm14
    movsd %xmm1, %xmm15
    mulsd %xmm15, %xmm15
    mulsd %xmm15, %xmm14
    addsd %xmm4, %xmm14
    movsd %xmm14, 8(%r12,%rax,1)
    
    # y-momentum: rho_L * u_L * v_L
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm2, %xmm14
    movsd %xmm14, 16(%r12,%rax,1)
    
    # z-momentum: rho_L * u_L * w_L
    movsd %xmm0, %xmm14
    mulsd %xmm1, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, 24(%r12,%rax,1)
    
    # energy: (E_L + p_L) * u_L
    movsd %xmm1, %xmm14
    movsd %xmm1, %xmm15
    mulsd %xmm15, %xmm15        # u_L^2
    movsd %xmm2, %xmm10
    movsd %xmm10, %xmm11
    mulsd %xmm11, %xmm11        # v_L^2
    addsd %xmm11, %xmm15
    movsd %xmm3, %xmm10
    movsd %xmm10, %xmm11
    mulsd %xmm11, %xmm11        # w_L^2
    addsd %xmm11, %xmm15        # u^2 + v^2 + w^2
    movsd const_half(%rip), %xmm10
    mulsd %xmm15, %xmm10        # 0.5*(...) 
    mulsd %xmm0, %xmm10         # rho*0.5*(...)
    addsd %xmm6, %xmm10         # + re_L
    addsd %xmm4, %xmm10         # + p_L = E_L + p_L
    mulsd %xmm14, %xmm10        # * u_L
    movsd %xmm10, 32(%r12,%rax,1)
    
    inc %rcx
    jmp .L_flux_loop
    
.L_flux_done:
    
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
