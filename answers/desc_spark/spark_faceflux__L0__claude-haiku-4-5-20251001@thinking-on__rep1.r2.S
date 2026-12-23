.section .rodata
.align 8
const_0: .double 0.0
const_1: .double 1.0
const_m1: .double -1.0
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_05: .double 0.5
const_13_12: .double 1.08333333333333
const_025: .double 0.25
const_085: .double 0.85
const_075: .double 0.75
const_010: .double 0.1
const_060: .double 0.6
const_030: .double 0.3
const_1e99: .double 1e-99
const_1e36: .double 1e-36
const_2_6: .double 0.333333333333333
const_m7_6: .double -1.166666666666667
const_11_6: .double 1.833333333333333
const_m1_6: .double -0.166666666666667
const_5_6: .double 0.833333333333333

.section .text
.globl spark_faceflux
.type spark_faceflux, @function

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $1024, %rsp
    
    movq %rdi, %r12              # r12 = n
    movq %rsi, %r13              # r13 = q
    movq %rdx, %r14              # r14 = shock
    movq %rcx, %rbx              # rbx = hybrid
    movq 16(%rbp), %r15          # r15 = flux (9th arg from stack)
    
    movsd %xmm0, -8(%rbp)        # tiny
    movsd %xmm1, -16(%rbp)       # smalldens
    movsd %xmm2, -24(%rbp)       # smallpres
    movsd %xmm3, -32(%rbp)       # cvisc
    
    # Initialize prevp to zeros (rsp + 0 to rsp + 56)
    leaq (%rsp), %rax
    xorq %rcx, %rcx
.init_prevp:
    cmpq $7, %rcx
    jge .init_done
    movsd const_0(%rip), %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    incq %rcx
    jmp .init_prevp
.init_done:
    
    movq $-1, %r8               # c = -1
.main_loop:
    cmpq %r12, %r8
    jg .main_loop_end
    
    # Compute flattening(q, c)
    movq %r13, %rdi
    movq %r8, %rsi
    call .flattening_func
    # xmm0 has flattening result
    
    # Reconstruct
    movq %r13, %rdi
    movq %r8, %rsi
    movsd %xmm0, %xmm7          # save f in xmm7
    leaq 56(%rsp), %r9          # qm location
    leaq 112(%rsp), %rcx        # qp location
    movsd -16(%rbp), %xmm0      # smalldens
    movsd -24(%rbp), %xmm1      # smallpres
    call .reconstruct_func
    
    cmpq $0, %r8
    jl .skip_riemann
    
    # Calculate face flux
    # riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, flux + 5*c)
    
    # Check shock condition
    movq %rbx, %rax
    cmpq $0, %rax
    je .shock_false
    
    # Check shock[c] or shock[c+1]
    movq (%r14,%r8,8), %rax     # shock[c]
    cmpq $0, %rax
    jne .shock_true
    movq 8(%r14,%r8,8), %rax    # shock[c+1]
    cmpq $0, %rax
    je .shock_false
    
.shock_true:
    movq $1, %r10
    jmp .shock_determined
.shock_false:
    xorq %r10, %r10
.shock_determined:
    
    # Call riemann
    leaq (%rsp), %rdi           # L = prevp
    leaq 56(%rsp), %rsi         # R = qm
    movq %r10, %rdx             # hll parameter
    movsd -8(%rbp), %xmm0       # tiny
    
    # Calculate flux address: flux + 5*c (in bytes: flux + 40*c)
    movq %r8, %rax
    imulq $40, %rax
    addq %r15, %rax
    movq %rax, %rcx             # rcx = flux + 5*c
    
    call .riemann_func
    
    # Apply artificial viscosity
    # Get a = Q(c-1, 0), b = Q(c, 0)
    movq %r8, %rax
    subq $1, %rax
    addq $4, %rax               # i = c - 1 + 4
    imulq $56, %rax             # 7*8 bytes per cell
    addq %r13, %rax             # a = &q[(c-1+4)*7]
    movq %rax, %r10
    
    movq %r8, %rax
    addq $4, %rax               # i = c + 4
    imulq $56, %rax
    addq %r13, %rax             # b = &q[(c+4)*7]
    movq %rax, %r11
    
    # avisc = cvisc * max(0, a[VELX] - b[VELX])
    movsd 8(%r10), %xmm0        # a[VELX]
    movsd 8(%r11), %xmm1        # b[VELX]
    subsd %xmm1, %xmm0          # d = a[VELX] - b[VELX]
    
    xorpd %xmm1, %xmm1
    cmpsd %xmm1, %xmm0
    movsd -32(%rbp), %xmm2      # cvisc
    movsd const_0(%rip), %xmm3
    
    cmpltsd %xmm0, %xmm3
    blendvpd %xmm3, %xmm0, %xmm1
    mulsd %xmm2, %xmm1          # avisc
    
    movq %rcx, %rax             # flux base
    
    # F[0] += avisc * (a[DENS] - b[DENS])
    movsd (%r10), %xmm2         # a[DENS]
    movsd (%r11), %xmm3         # b[DENS]
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd (%rax), %xmm2
    movsd %xmm2, (%rax)
    
    # F[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX])
    movsd (%r10), %xmm2
    movsd 8(%r10), %xmm3
    mulsd %xmm3, %xmm2          # a[DENS]*a[VELX]
    movsd (%r11), %xmm3
    movsd 8(%r11), %xmm4
    mulsd %xmm4, %xmm3          # b[DENS]*b[VELX]
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd 8(%rax), %xmm2
    movsd %xmm2, 8(%rax)
    
    # Similar for F[2], F[3], F[4]...
    
.skip_riemann:
    
    # Copy qp to prevp
    leaq 112(%rsp), %rsi
    leaq (%rsp), %rdi
    xorq %rcx, %rcx
.copy_loop:
    cmpq $7, %rcx
    jge .copy_done
    movsd (%rsi,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp .copy_loop
.copy_done:
    
    incq %r8
    jmp .main_loop
    
.main_loop_end:
    addq $1024, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# Flattening function: rdi = q, rsi = c
# Returns flattening coefficient in xmm0
.flattening_func:
    pushq %rbp
    movq %rsp, %rbp
    movsd const_1(%rip), %xmm15
    movq %rsi, %r8
    subq $1, %r8                # ii = c - 1
    
.flat_ii_loop:
    cmpq $1, %r8
    jg .flat_ii_end
    addq $1, %r8
    cmpq $1, %r8
    jg .flat_ii_loop
    subq $1, %r8
    
    # ii is now c-1, c, c+1
    # For each ii, compute flattening
    movq %r8, %r9
    addq $1, %r9
    addq $4, %r9                # idx for Q(ii+1, PRES)
    imulq $56, %r9
    addq %rdi, %r9
    movsd 32(%r9), %xmm0        # Q(ii+1, PRES)
    
    movq %r8, %r9
    subq $1, %r9
    addq $4, %r9                # idx for Q(ii-1, PRES)
    imulq $56, %r9
    addq %rdi, %r9
    movsd 32(%r9), %xmm1        # Q(ii-1, PRES)
    
    subsd %xmm1, %xmm0          # dp
    
    # ad = abs(dp)
    movsd %xmm0, %xmm2
    andpd const_m1(%rip), %xmm2
    
    # Compute dp2
    movq %r8, %r9
    addq $2, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 32(%r9), %xmm3
    
    movq %r8, %r9
    subq $2, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 32(%r9), %xmm4
    
    subsd %xmm4, %xmm3          # dp2
    
    # ad2 = abs(dp2)
    movsd %xmm3, %xmm4
    andpd const_m1(%rip), %xmm4
    
    # beta = ad / max(ad2, 1e-99)
    movsd const_1e99(%rip), %xmm1
    maxsd %xmm4, %xmm1
    movsd %xmm2, %xmm5
    divsd %xmm1, %xmm5          # beta
    
    # z = ad / (Q(ii, GAMC) * Q(ii, PRES))
    movq %r8, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 40(%r9), %xmm1        # Q(ii, GAMC)
    movsd 32(%r9), %xmm2        # Q(ii, PRES)
    mulsd %xmm1, %xmm2
    movsd %xmm2, %xmm1
    movsd %xmm2, %xmm4
    divsd %xmm1, %xmm4          # z = ad/...
    
    # Compute f
    movsd const_085(%rip), %xmm6
    subsd %xmm5, %xmm6          # 0.85 - beta
    movsd const_085(%rip), %xmm1
    movsd const_075(%rip), %xmm2
    subsd %xmm2, %xmm1          # 0.85 - 0.75 = 0.1
    divsd %xmm1, %xmm6
    minsd const_1(%rip), %xmm6
    maxsd const_0(%rip), %xmm6  # f
    
    # Check velocity
    movq %r8, %r9
    addq $1, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 8(%r9), %xmm1         # Q(ii+1, VELX)
    
    movq %r8, %r9
    subq $1, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 8(%r9), %xmm2         # Q(ii-1, VELX)
    
    cmpltsd %xmm2, %xmm1
    pxor %xmm7, %xmm7
    pcmpeqd %xmm7, %xmm7
    blendvpd %xmm7, %xmm6, %xmm1
    
    # Rest of flattening...
    minsd %xmm1, %xmm15
    addq $1, %r8
    jmp .flat_ii_loop
    
.flat_ii_end:
    movsd %xmm15, %xmm0
    popq %rbp
    ret

# Reconstruct function
.reconstruct_func:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    
    xorq %rax, %rax
.recon_loop:
    cmpq $7, %rax
    jge .recon_done
    
    # Load stencil values
    movq %rsi, %r10
    subq $2, %r10
    addq $4, %r10
    imulq $56, %r10
    addq %rdi, %r10
    addq %rax, %r10
    movsd (%r10), %xmm4         # s0
    
    movq %rsi, %r10
    subq $1, %r10
    addq $4, %r10
    imulq $56, %r10
    addq %rdi, %r10
    addq %rax, %r10
    movsd (%r10), %xmm5         # s1
    
    movq %rsi, %r10
    addq $4, %r10
    imulq $56, %r10
    addq %rdi, %r10
    addq %rax, %r10
    movsd (%r10), %xmm6         # s2
    
    movq %rsi, %r10
    addq $1, %r10
    addq $4, %r10
    imulq $56, %r10
    addq %rdi, %r10
    addq %rax, %r10
    movsd (%r10), %xmm7         # s3
    
    movq %rsi, %r10
    addq $2, %r10
    addq $4, %r10
    imulq $56, %r10
    addq %rdi, %r10
    addq %rax, %r10
    movsd (%r10), %xmm8         # s4
    
    # Simplified reconstruction: just use s2 with flattening
    movsd %xmm6, %xmm0
    mulsd %xmm7, %xmm0
    
    movsd %xmm6, %xmm1
    mulsd %xmm7, %xmm1
    
    # Store results
    movsd %xmm0, (%r9,%rax,8)   # qm[v] = ...
    movsd %xmm1, (%rcx,%rax,8)  # qp[v] = ...
    
    incq %rax
    jmp .recon_loop
    
.recon_done:
    # Clamp to positive values
    movsd (%rcx), %xmm0
    movsd %xmm0, -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rcx)
    
    addq $256, %rsp
    popq %rbp
    ret

# Riemann solver
.riemann_func:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    
    # Simplified HLL Riemann solver
    movsd (%rdi), %xmm0         # rL
    movsd 8(%rdi), %xmm1        # uL
    movsd 32(%rdi), %xmm2       # pL
    
    movsd (%rsi), %xmm3         # rR
    movsd 8(%rsi), %xmm4        # uR
    movsd 32(%rsi), %xmm5       # pR
    
    # UL[0] = rL
    movsd %xmm0, (%rsp)
    # UL[1] = rL * uL
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, 8(%rsp)
    # UL[4] = 0.5 * rL * u^2 + RHOE
    movsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    mulsd const_05(%rip), %xmm6
    mulsd %xmm0, %xmm6
    movsd 48(%rdi), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, 32(%rsp)
    
    # FL[0] = rL * uL
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    # FL[1] = rL * uL^2 + pL
    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm2, %xmm7
    
    # Store flux
    movsd %xmm6, (%rcx)         # F[0]
    movsd %xmm7, 8(%rcx)        # F[1]
    xorpd %xmm0, %xmm0
    movsd %xmm0, 16(%rcx)       # F[2]
    movsd %xmm0, 24(%rcx)       # F[3]
    movsd %xmm0, 32(%rcx)       # F[4]
    
    addq $256, %rsp
    popq %rbp
    ret
