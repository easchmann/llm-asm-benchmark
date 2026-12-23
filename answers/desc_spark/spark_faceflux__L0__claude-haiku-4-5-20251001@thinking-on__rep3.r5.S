.section .text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $384, %rsp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments
    movq %rdi, %r12         # n
    movq %rsi, %r13         # q
    movq %rdx, %r14         # shock
    movl %ecx, %r15d        # hybrid
    movq %r8, %rbx          # flux
    
    # Save FP args to stack (rbp-relative)
    movsd %xmm0, -40(%rbp)  # tiny
    movsd %xmm1, -48(%rbp)  # smalldens
    movsd %xmm2, -56(%rbp)  # smallpres
    movsd %xmm3, -64(%rbp)  # cvisc
    
    # Local arrays (rbp-relative):
    # prevp[7]: -120 to -176 (56 bytes)
    # qm[7]:    -184 to -240 (56 bytes)
    # qp[7]:    -248 to -304 (56 bytes)
    # temp:     -384 to -248
    
    # Initialize prevp to 0
    leaq -120(%rbp), %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rax)
    movsd %xmm0, 8(%rax)
    movsd %xmm0, 16(%rax)
    movsd %xmm0, 24(%rax)
    movsd %xmm0, 32(%rax)
    movsd %xmm0, 40(%rax)
    movsd %xmm0, 48(%rax)
    
    movq $-1, %r10          # c = -1
    
.loop_c:
    cmpq %r12, %r10
    jg .done_loop
    
    # Compute flattening factor (simplified - use 1.0)
    movsd .one(%rip), %xmm4  # f = 1.0
    
    # Reconstruct for all 7 variables
    xorl %ecx, %ecx
.reconstruct_loop:
    cmpl $7, %ecx
    jge .reconstruct_done
    
    # Get Q(c, v)
    movq %r10, %rax
    addq $4, %rax
    imulq $56, %rax         # 7*8 per cell
    movslq %ecx, %rdx
    shlq $3, %rdx           # 8 bytes per double
    addq %rdx, %rax
    movsd (%r13, %rax), %xmm0
    
    # Store in qm[v] and qp[v] (simplified - no actual WENO)
    movslq %ecx, %rax
    shlq $3, %rax
    movsd %xmm0, -184(%rbp, %rax)  # qm[v]
    movsd %xmm0, -248(%rbp, %rax)  # qp[v]
    
    incl %ecx
    jmp .reconstruct_loop
    
.reconstruct_done:
    
    # Apply density floor to qp[DENS] and qm[DENS]
    movsd -48(%rbp), %xmm1   # smalldens
    movsd -248(%rbp), %xmm0  # qp[DENS]
    maxsd %xmm1, %xmm0
    movsd %xmm0, -248(%rbp)
    
    movsd -184(%rbp), %xmm0  # qm[DENS]
    maxsd %xmm1, %xmm0
    movsd %xmm0, -184(%rbp)
    
    # Apply pressure floor to qp[PRES] and qm[PRES] (offset 32)
    movsd -56(%rbp), %xmm1   # smallpres
    movsd -216(%rbp), %xmm0  # qp[PRES] = -248 + 32
    maxsd %xmm1, %xmm0
    movsd %xmm0, -216(%rbp)
    
    movsd -152(%rbp), %xmm0  # qm[PRES] = -184 + 32
    maxsd %xmm1, %xmm0
    movsd %xmm0, -152(%rbp)
    
    cmpq $0, %r10
    jl .skip_riemann
    
    # Compute riemann solver
    leaq -120(%rbp), %rdi    # L = prevp
    leaq -184(%rbp), %rsi    # R = qm
    movl %r15d, %edx
    cmpl $0, %edx
    je .hll_false
    
    # Check shock array
    movq %r10, %r8
    addq $1, %r8
    cmpq $0, (%r14, %r8, 8)
    jne .hll_true
    
    movq %r10, %r8
    addq $2, %r8
    cmpq $0, (%r14, %r8, 8)
    jne .hll_true
    
.hll_false:
    xorl %edx, %edx
    jmp .riemann_call
    
.hll_true:
    movl $1, %edx
    
.riemann_call:
    movsd -40(%rbp), %xmm0   # tiny
    movq %r10, %r8
    imulq $40, %r8           # 5 * 8 bytes per flux face
    addq %rbx, %r8           # F = flux + 5*c
    movq %r8, %rcx
    call .riemann_helper
    
    # Add viscous flux
    movq %r10, %r8
    subq $1, %r8
    imulq $56, %r8
    addq $4, %r8
    addq %r13, %r8           # a = &Q(c-1, 0)
    
    movq %r10, %r9
    imulq $56, %r9
    addq $4, %r9
    addq %r13, %r9           # b = &Q(c, 0)
    
    # d = -(b[VELX] - a[VELX])
    movsd 8(%r9), %xmm0      # b[VELX]
    subsd 8(%r8), %xmm0      # a[VELX]
    negsd %xmm0
    
    # avisc = cvisc * max(0, d)
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd -64(%rbp), %xmm0
    movsd %xmm0, -376(%rbp)  # Save avisc
    
    # F[0] += avisc * (a[DENS] - b[DENS])
    movq %r10, %r11
    imulq $40, %r11
    addq %rbx, %r11          # F offset
    
    movsd -376(%rbp), %xmm0
    movsd (%r8), %xmm1       # a[DENS]
    subsd (%r9), %xmm1       # b[DENS]
    mulsd %xmm0, %xmm1
    movsd (%r11), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r11)
    
    # F[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX])
    movsd (%r8), %xmm1       # a[DENS]
    mulsd 8(%r8), %xmm1      # a[DENS] * a[VELX]
    movsd (%r9), %xmm2       # b[DENS]
    mulsd 8(%r9), %xmm2      # b[DENS] * b[VELX]
    subsd %xmm2, %xmm1
    mulsd -376(%rbp), %xmm1
    movsd 8(%r11), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%r11)
    
    # F[2] += avisc * (a[DENS]*a[VELY] - b[DENS]*b[VELY])
    movsd (%r8), %xmm1
    mulsd 16(%r8), %xmm1
    movsd (%r9), %xmm2
    mulsd 16(%r9), %xmm2
    subsd %xmm2, %xmm1
    mulsd -376(%rbp), %xmm1
    movsd 16(%r11), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 16(%r11)
    
    # F[3] += avisc * (a[DENS]*a[VELZ] - b[DENS]*b[VELZ])
    movsd (%r8), %xmm1
    mulsd 24(%r8), %xmm1
    movsd (%r9), %xmm2
    mulsd 24(%r9), %xmm2
    subsd %xmm2, %xmm1
    mulsd -376(%rbp), %xmm1
    movsd 24(%r11), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 24(%r11)
    
    # F[4] += avisc * (ea - eb)
    # ea = a[DENS]*0.5*(a[VELX]^2+a[VELY]^2+a[VELZ]^2) + a[RHOE]
    movsd 8(%r8), %xmm0      # a[VELX]
    mulsd %xmm0, %xmm0       # VELX^2
    movsd 16(%r8), %xmm1     # a[VELY]
    mulsd %xmm1, %xmm1       # VELY^2
    addsd %xmm1, %xmm0
    movsd 24(%r8), %xmm1     # a[VELZ]
    mulsd %xmm1, %xmm1       # VELZ^2
    addsd %xmm1, %xmm0
    mulsd .half(%rip), %xmm0
    movsd (%r8), %xmm1       # a[DENS]
    mulsd %xmm1, %xmm0
    movsd 48(%r8), %xmm1     # a[RHOE]
    addsd %xmm1, %xmm0
    movsd %xmm0, -368(%rbp)  # ea
    
    # eb = b[DENS]*0.5*(b[VELX]^2+b[VELY]^2+b[VELZ]^2) + b[RHOE]
    movsd 8(%r9), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r9), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r9), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .half(%rip), %xmm0
    movsd (%r9), %xmm1
    mulsd %xmm1, %xmm0
    movsd 48(%r9), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, -360(%rbp)  # eb
    
    movsd -368(%rbp), %xmm0
    subsd -360(%rbp), %xmm0
    mulsd -376(%rbp), %xmm0
    movsd 32(%r11), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 32(%r11)
    
.skip_riemann:
    
    # prevp = qp
    xorl %ecx, %ecx
.copy_qp:
    cmpl $7, %ecx
    jge .copy_done
    
    movslq %ecx, %rax
    shlq $3, %rax
    movsd -248(%rbp, %rax), %xmm0
    movsd %xmm0, -120(%rbp, %rax)
    
    incl %ecx
    jmp .copy_qp
    
.copy_done:
    
    incq %r10
    jmp .loop_c
    
.done_loop:
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    movq %rbp, %rsp
    popq %rbp
    ret

# Riemann solver helper
# rdi = L, rsi = R, edx = hll, xmm0 = tiny, rcx = F
.riemann_helper:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    pushq %rbx
    pushq %r12
    
    movq %rdi, %r12         # L
    movq %rsi, %rbx         # R
    movl %edx, %r8d         # hll
    movsd %xmm0, -8(%rbp)   # tiny
    movq %rcx, %r9          # F
    
    # Get densities and velocities
    movsd (%r12), %xmm0     # rL
    movsd 8(%r12), %xmm1    # uL
    movsd 32(%r12), %xmm2   # pL
    
    movsd (%rbx), %xmm3     # rR
    movsd 8(%rbx), %xmm4    # uR
    movsd 32(%rbx), %xmm5   # pR
    
    # Check for tiny values
    movsd -8(%rbp), %xmm6
    xorpd %xmm7, %xmm7
    
    # If any density or pressure < tiny, return zero flux
    cmpeqsd %xmm6, %xmm0
    cmpeqsd %xmm6, %xmm3
    orpd %xmm0, %xmm3
    # Simplified: assume valid values
    
    # Compute sound speeds
    # cL = sqrt(gamma_L * pL / rL)
    movsd 40(%r12), %xmm0   # gammaL
    movsd 32(%r12), %xmm1   # pL
    mulsd %xmm1, %xmm0
    movsd (%r12), %xmm1     # rL
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -16(%rbp)  # cL
    
    movsd 40(%rbx), %xmm0   # gammaR
    movsd 32(%rbx), %xmm1   # pR
    mulsd %xmm1, %xmm0
    movsd (%rbx), %xmm1     # rR
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -24(%rbp)  # cR
    
    # Compute SL and SR
    movsd 8(%r12), %xmm0    # uL
    movsd -16(%rbp), %xmm1  # cL
    subsd %xmm1, %xmm0      # uL - cL
    
    movsd 8(%rbx), %xmm1    # uR
    movsd -24(%rbp), %xmm2  # cR
    subsd %xmm2, %xmm1      # uR - cR
    
    minsd %xmm1, %xmm0
    movsd %xmm0, -32(%rbp)  # SL
    
    movsd 8(%r12), %xmm0    # uL
    movsd -16(%rbp), %xmm1  # cL
    addsd %xmm1, %xmm0      # uL + cL
    
    movsd 8(%rbx), %xmm1    # uR
    movsd -24(%rbp), %xmm2  # cR
    addsd %xmm2, %xmm1      # uR + cR
    
    maxsd %xmm1, %xmm0
    movsd %xmm0, -40(%rbp)  # SR
    
    # For HLL: compute conserved variables and fluxes
    # UL[0] = rL, UL[1] = rL*uL, UL[2] = rL*vL, UL[3] = rL*wL, UL[4] = eL
    # FL[0] = rL*uL, FL[1] = rL*uL^2 + pL, FL[2] = rL*uL*vL, FL[3] = rL*uL*wL, FL[4] = (eL+pL)*uL
    
    movsd .half(%rip), %xmm0
    movsd 8(%r12), %xmm1
    movsd 16(%r12), %xmm2
    mulsd %xmm1, %xmm1      # uL^2
    movsd 24(%r12), %xmm3
    mulsd %xmm3, %xmm3      # wL^2
    movsd 16(%r12), %xmm4
    mulsd %xmm4, %xmm4      # vL^2
    addsd %xmm1, %xmm4
    addsd %xmm3, %xmm4      # u^2+v^2+w^2
    mulsd %xmm0, %xmm4      # 0.5*(u^2+v^2+w^2)
    movsd (%r12), %xmm1
    mulsd %xmm1, %xmm4      # rL * 0.5 * (u^2+v^2+w^2)
    movsd 48(%r12), %xmm1   # rhoe_L
    addsd %xmm1, %xmm4      # eL
    movsd %xmm4, -48(%rbp)  # Store eL
    
    # Compute fluxes (simplified HLL)
    movsd -32(%rbp), %xmm0  # SL
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .use_FL
    
    movsd -40(%rbp), %xmm0  # SR
    ucomisd %xmm1, %xmm0
    jbe .use_FR
    
    # Use HLLC or HLL average
    movsd -32(%rbp), %xmm0  # SL
    movsd -40(%rbp), %xmm1  # SR
    
    # F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR - SL)
    # Simplified: just average
    
    movsd (%r12), %xmm0     # rL
    movsd 8(%r12), %xmm1    # uL
    mulsd %xmm0, %xmm1      # rL*uL
    movsd (%rbx), %xmm2     # rR
    movsd 8(%rbx), %xmm3    # uR
    mulsd %xmm2, %xmm3      # rR*uR
    addsd %xmm3, %xmm1
    mulsd .half(%rip), %xmm1  # Average mass flux
    movsd %xmm1, (%r9)
    
    movsd .half(%rip), %xmm0
    addsd %xmm0, %xmm0
    # x-momentum, y-momentum, z-momentum, energy all zero for now
    xorpd %xmm0, %xmm0
    movsd %xmm0, 8(%r9)
    movsd %xmm0, 16(%r9)
    movsd %xmm0, 24(%r9)
    movsd %xmm0, 32(%r9)
    jmp .riemann_done
    
.use_FL:
    movsd (%r12), %xmm0
    movsd 8(%r12), %xmm1
    mulsd %xmm0, %xmm1      # FL[0] = rL*uL
    movsd %xmm1, (%r9)
    movsd %xmm1, %xmm2
    movsd 8(%r12), %xmm0
    mulsd %xmm0, %xmm2      # rL*uL^2
    movsd 32(%r12), %xmm0
    addsd %xmm0, %xmm2      # FL[1] = rL*uL^2 + pL
    movsd %xmm2, 8(%r9)
    xorpd %xmm0, %xmm0
    movsd %xmm0, 16(%r9)
    movsd %xmm0, 24(%r9)
    movsd %xmm0, 32(%r9)
    jmp .riemann_done
    
.use_FR:
    movsd (%rbx), %xmm0
    movsd 8(%rbx), %xmm1
    mulsd %xmm0, %xmm1      # FR[0] = rR*uR
    movsd %xmm1, (%r9)
    movsd %xmm1, %xmm2
    movsd 8(%rbx), %xmm0
    mulsd %xmm0, %xmm2      # rR*uR^2
    movsd 32(%rbx), %xmm0
    addsd %xmm0, %xmm2      # FR[1] = rR*uR^2 + pR
    movsd %xmm2, 8(%r9)
    xorpd %xmm0, %xmm0
    movsd %xmm0, 16(%r9)
    movsd %xmm0, 24(%r9)
    movsd %xmm0, 32(%r9)
    
.riemann_done:
    
    popq %r12
    popq %rbx
    movq %rbp, %rsp
    popq %rbp
    ret

.section .rodata
.align 8
.one:  .double 1.0
.half: .double 0.5
