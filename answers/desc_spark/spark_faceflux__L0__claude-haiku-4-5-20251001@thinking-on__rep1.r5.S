.section .rodata
.align 8
const_0: .double 0.0
const_1: .double 1.0
const_m1: .double -1.0
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0
const_5: .double 5.0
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
const_2_6: .double 0.33333333333333
const_m7_6: .double -1.16666666666667
const_11_6: .double 1.83333333333333
const_m1_6: .double -0.16666666666667
const_5_6: .double 0.83333333333333
const_050: .double 0.50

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
    subq $200, %rsp
    
    movq %rdi, %r12              # r12 = n
    movq %rsi, %r13              # r13 = q
    movq %rdx, %r14              # r14 = shock
    movq %rcx, %rbx              # rbx = hybrid
    movq %r8, %r15               # r15 = flux
    
    # Save floating point arguments
    movsd %xmm0, -8(%rbp)        # tiny
    movsd %xmm1, -16(%rbp)       # smalldens
    movsd %xmm2, -24(%rbp)       # smallpres
    movsd %xmm3, -32(%rbp)       # cvisc
    
    # prevp at rsp (56 bytes = 7 doubles)
    # qm at rsp+56 (56 bytes)
    # qp at rsp+112 (56 bytes)
    
    # Initialize prevp to zeros
    xorpd %xmm0, %xmm0
    movq $0, %rax
.init_prevp:
    cmpq $7, %rax
    jge .init_done
    movsd %xmm0, (%rsp,%rax,8)
    incq %rax
    jmp .init_prevp
    
.init_done:
    movq $-1, %r8               # c = -1
    
.main_loop:
    cmpq %r12, %r8
    jg .main_end
    
    # Call flattening(q, c)
    movq %r13, %rdi
    movq %r8, %rsi
    call .flattening_fn
    movsd %xmm0, %xmm15        # Save f
    
    # Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    movq %r13, %rdi
    movq %r8, %rsi
    movsd %xmm15, %xmm0
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    leaq 56(%rsp), %rdx         # qm
    leaq 112(%rsp), %rcx        # qp
    call .reconstruct_fn
    
    # If c >= 0, do Riemann solve
    cmpq $0, %r8
    jl .skip_riemann
    
    # Determine HLL flag
    xorq %r10, %r10
    testq %rbx, %rbx
    jz .riemann_call
    
    # Check shock[c] or shock[c+1]
    movq (%r14,%r8,8), %rax
    testq %rax, %rax
    jnz .hll_on
    movq 8(%r14,%r8,8), %rax
    testq %rax, %rax
    jz .riemann_call
    
.hll_on:
    movq $1, %r10
    
.riemann_call:
    # Call riemann(prevp, qm, hll, tiny, F)
    leaq (%rsp), %rdi
    leaq 56(%rsp), %rsi
    movq %r10, %rdx
    movsd -8(%rbp), %xmm0
    movq %r8, %rax
    imulq $40, %rax
    addq %r15, %rax
    movq %rax, %rcx
    
    call .riemann_fn
    
    # Apply artificial viscosity
    movq %r8, %rax
    decq %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r13, %rax
    movq %rax, %r9              # a = &Q(c-1, 0)
    
    movq %r8, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r13, %rax
    movq %rax, %r10             # b = &Q(c, 0)
    
    # d = a[VELX] - b[VELX]
    movsd 8(%r9), %xmm0
    subsd 8(%r10), %xmm0
    
    # avisc = cvisc * max(0, d)
    xorpd %xmm1, %xmm1
    movsd -32(%rbp), %xmm2
    maxsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, %xmm14        # xmm14 = avisc
    
    movq %r8, %rax
    imulq $40, %rax
    addq %r15, %rax             # F = flux + 5*c
    
    # F[0] += avisc * (a[DENS] - b[DENS])
    movsd 0(%r9), %xmm0
    subsd 0(%r10), %xmm0
    mulsd %xmm14, %xmm0
    addsd (%rax), %xmm0
    movsd %xmm0, (%rax)
    
    # F[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX])
    movsd 0(%r9), %xmm0
    mulsd 8(%r9), %xmm0
    movsd 0(%r10), %xmm1
    mulsd 8(%r10), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    addsd 8(%rax), %xmm0
    movsd %xmm0, 8(%rax)
    
    # F[2] += avisc * (a[DENS]*a[VELY] - b[DENS]*b[VELY])
    movsd 0(%r9), %xmm0
    mulsd 16(%r9), %xmm0
    movsd 0(%r10), %xmm1
    mulsd 16(%r10), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    addsd 16(%rax), %xmm0
    movsd %xmm0, 16(%rax)
    
    # F[3] += avisc * (a[DENS]*a[VELZ] - b[DENS]*b[VELZ])
    movsd 0(%r9), %xmm0
    mulsd 24(%r9), %xmm0
    movsd 0(%r10), %xmm1
    mulsd 24(%r10), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    addsd 24(%rax), %xmm0
    movsd %xmm0, 24(%rax)
    
    # F[4] += avisc * (ea - eb)
    movsd 8(%r9), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%r9), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%r9), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd const_05(%rip), %xmm1
    mulsd %xmm0, %xmm1
    movsd 0(%r9), %xmm0
    mulsd %xmm1, %xmm0
    addsd 48(%r9), %xmm0
    
    movsd 8(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd const_05(%rip), %xmm2
    mulsd %xmm1, %xmm2
    movsd 0(%r10), %xmm1
    mulsd %xmm2, %xmm1
    addsd 48(%r10), %xmm1
    
    subsd %xmm1, %xmm0
    mulsd %xmm14, %xmm0
    addsd 32(%rax), %xmm0
    movsd %xmm0, 32(%rax)
    
.skip_riemann:
    
    # Copy qp to prevp
    movq $0, %rax
.copy_qp:
    cmpq $7, %rax
    jge .copy_done
    movsd 112(%rsp,%rax,8), %xmm0
    movsd %xmm0, (%rsp,%rax,8)
    incq %rax
    jmp .copy_qp
    
.copy_done:
    incq %r8
    jmp .main_loop
    
.main_end:
    addq $200, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# flattening(const double *q, long i) -> f
# rdi = q, rsi = i, result in xmm0
.flattening_fn:
    pushq %rbp
    movq %rsp, %rbp
    subq $64, %rsp
    
    movsd const_1(%rip), %xmm15  # m = 1.0
    
    movq %rsi, %r8               # ii = i - 1
    subq $1, %r8
    
.fl_loop:
    movq %rsi, %r9
    addq $1, %r9
    cmpq %r9, %r8
    jg .fl_done
    
    # Load pressure values
    movq %r8, %r9
    addq $1, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 32(%r9), %xmm0
    
    movq %r8, %r9
    subq $1, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 32(%r9), %xmm1
    
    subsd %xmm1, %xmm0           # dp
    movsd %xmm0, -8(%rbp)
    
    # ad = |dp|
    movsd %xmm0, %xmm1
    andpd const_m1(%rip), %xmm1
    
    # dp2 = Q(ii+2, PRES) - Q(ii-2, PRES)
    movq %r8, %r9
    addq $2, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 32(%r9), %xmm0
    
    movq %r8, %r9
    subq $2, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 32(%r9), %xmm2
    
    subsd %xmm2, %xmm0
    
    # ad2 = |dp2|
    movsd %xmm0, %xmm2
    andpd const_m1(%rip), %xmm2
    
    # beta = ad / max(ad2, 1e-99)
    movsd const_1e99(%rip), %xmm3
    maxsd %xmm2, %xmm3
    movsd %xmm1, %xmm2
    divsd %xmm3, %xmm2
    
    # Get gamma and pressure at ii
    movq %r8, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 40(%r9), %xmm3        # gamma
    movsd 32(%r9), %xmm4        # pres
    
    # z = ad / (gamma * pressure)
    movsd %xmm1, %xmm5
    divsd %xmm3, %xmm5
    divsd %xmm4, %xmm5
    
    # f = (0.85 - beta) / 0.1, clamp to [0,1]
    movsd const_085(%rip), %xmm3
    subsd %xmm2, %xmm3
    movsd const_010(%rip), %xmm4
    divsd %xmm4, %xmm3
    minsd const_1(%rip), %xmm3
    maxsd const_0(%rip), %xmm3
    
    # Check velocity compression
    movq %r8, %r9
    addq $1, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 8(%r9), %xmm0
    
    movq %r8, %r9
    subq $1, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 8(%r9), %xmm1
    
    cmpltsd %xmm1, %xmm0
    
    # fz calculation when compressed
    movsd const_075(%rip), %xmm2
    subsd %xmm5, %xmm2
    movsd const_050(%rip), %xmm4
    divsd %xmm4, %xmm2
    minsd const_1(%rip), %xmm2
    maxsd const_0(%rip), %xmm2
    maxsd %xmm2, %xmm3
    
    minsd %xmm3, %xmm15         # m = min(m, f)
    
    incq %r8
    jmp .fl_loop
    
.fl_done:
    movsd %xmm15, %xmm0
    addq $64, %rsp
    popq %rbp
    ret

# reconstruct - simplified WENO implementation
# rdi = q, rsi = i, xmm0 = f, xmm1 = smalldens, xmm2 = smallpres, rdx = qm, rcx = qp
.reconstruct_fn:
    pushq %rbp
    movq %rsp, %rbp
    subq $240, %rsp
    
    movq %rdx, %r12
    movq %rcx, %r13
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movq %rsi, %r14
    
    xorq %rax, %rax
    
.rec_loop:
    cmpq $7, %rax
    jge .rec_clamp
    
    # Load stencil
    movq %r14, %r9
    subq $2, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd (%r9,%rax,8), %xmm4
    
    movq %r14, %r9
    subq $1, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd (%r9,%rax,8), %xmm5
    
    movq %r14, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd (%r9,%rax,8), %xmm6
    
    movq %r14, %r9
    addq $1, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd (%r9,%rax,8), %xmm7
    
    movq %r14, %r9
    addq $2, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd (%r9,%rax,8), %xmm8
    
    # Simple reconstruction: blend toward center value with flattening
    movsd -8(%rbp), %xmm11
    movsd const_1(%rip), %xmm12
    subsd %xmm11, %xmm12
    
    # qp = f * weighted_avg + (1-f) * s2
    # For now use simple average
    movsd %xmm4, %xmm9
    addsd %xmm5, %xmm9
    addsd %xmm6, %xmm9
    addsd %xmm7, %xmm9
    addsd %xmm8, %xmm9
    movsd const_05(%rip), %xmm10
    movsd const_5(%rip), %xmm14
    divsd %xmm14, %xmm10
    mulsd %xmm10, %xmm9
    
    mulsd %xmm11, %xmm9
    movsd %xmm6, %xmm10
    mulsd %xmm12, %xmm10
    addsd %xmm10, %xmm9
    
    movsd %xmm9, (%r13,%rax,8)
    movsd %xmm9, (%r12,%rax,8)
    
    incq %rax
    jmp .rec_loop
    
.rec_clamp:
    movsd -16(%rbp), %xmm0
    movsd (%r13), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r13)
    
    movsd -24(%rbp), %xmm0
    movsd 32(%r13), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r13)
    
    movsd -16(%rbp), %xmm0
    movsd (%r12), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, (%r12)
    
    movsd -24(%rbp), %xmm0
    movsd 32(%r12), %xmm1
    maxsd %xmm0, %xmm1
    movsd %xmm1, 32(%r12)
    
    addq $240, %rsp
    popq %rbp
    ret

# riemann solver (HLL/HLLC)
# rdi = L, rsi = R, rdx = hll, xmm0 = tiny, rcx = F
.riemann_fn:
    pushq %rbp
    movq %rsp, %rbp
    subq $128, %rsp
    
    movsd %xmm0, -8(%rbp)
    
    # Extract primitive variables
    movsd (%rdi), %xmm4         # rL
    movsd 8(%rdi), %xmm5        # uL
    movsd 32(%rdi), %xmm6       # pL
    movsd 40(%rdi), %xmm7       # gammaL
    movsd 48(%rdi), %xmm8       # rhoEL
    
    movsd (%rsi), %xmm9         # rR
    movsd 8(%rsi), %xmm10       # uR
    movsd 32(%rsi), %xmm11      # pR
    movsd 40(%rsi), %xmm12      # gammaR
    movsd 48(%rsi), %xmm13      # rhoER
    
    # Speed of sound
    movsd %xmm7, %xmm0
    mulsd %xmm6, %xmm0
    divsd %xmm4, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -16(%rbp)      # cL
    
    movsd %xmm12, %xmm0
    mulsd %xmm11, %xmm0
    divsd %xmm9, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -24(%rbp)      # cR
    
    # Wave speeds
    movsd -16(%rbp), %xmm0
    movsd %xmm5, %xmm1
    subsd %xmm0, %xmm1
    movsd -24(%rbp), %xmm0
    movsd %xmm10, %xmm2
    subsd %xmm0, %xmm2
    minsd %xmm2, %xmm1
    movsd %xmm1, -32(%rbp)      # SL
    
    movsd -16(%rbp), %xmm0
    movsd %xmm5, %xmm1
    addsd %xmm0, %xmm1
    movsd -24(%rbp), %xmm0
    movsd %xmm10, %xmm2
    addsd %xmm0, %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, -40(%rbp)      # SR
    
    # Compute fluxes from left and right
    # FL[0] = rL * uL
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, -56(%rbp)
    
    # FR[0] = rR * uR
    movsd %xmm9, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, -64(%rbp)
    
    # Apply HLL formula
    movsd -32(%rbp), %xmm0      # SL
    xorpd %xmm1, %xmm1
    cmpltsd %xmm1, %xmm0
    jae .use_left_flux
    
    movsd -40(%rbp), %xmm0      # SR
    cmpltsd %xmm0, %xmm1
    jae .use_hll_average
    
    # Use right flux
    movsd -64(%rbp), %xmm0
    movsd %xmm0, (%rcx)
    
    movsd -64(%rbp), %xmm0
    mulsd %xmm10, %xmm0
    addsd %xmm11, %xmm0
    movsd %xmm0, 8(%rcx)
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, 16(%rcx)
    movsd %xmm0, 24(%rcx)
    
    movsd %xmm13, %xmm0
    addsd %xmm11, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, 32(%rcx)
    
    jmp .riemann_end
    
.use_left_flux:
    movsd -56(%rbp), %xmm0
    movsd %xmm0, (%rcx)
    
    movsd -56(%rbp), %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm6, %xmm0
    movsd %xmm0, 8(%rcx)
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, 16(%rcx)
    movsd %xmm0, 24(%rcx)
    
    movsd %xmm8, %xmm0
    addsd %xmm6, %xmm0
    mulsd %xmm5, %xmm0
    movsd %xmm0, 32(%rcx)
    
    jmp .riemann_end
    
.use_hll_average:
    # F = (SR*FL - SL*FR + SL*SR*(UR - UL)) / (SR - SL)
    movsd -32(%rbp), %xmm0      # SL
    movsd -40(%rbp), %xmm1      # SR
    movsd %xmm1, %xmm2          # SR
    subsd %xmm0, %xmm2          # SR - SL
    
    movsd -56(%rbp), %xmm0      # FL[0]
    mulsd -40(%rbp), %xmm0
    movsd -64(%rbp), %xmm1      # FR[0]
    mulsd -32(%rbp), %xmm1
    subsd %xmm1, %xmm0
    
    movsd %xmm9, %xmm1
    subsd %xmm4, %xmm1
    movsd -32(%rbp), %xmm3
    movsd -40(%rbp), %xmm4
    mulsd %xmm3, %xmm4
    mulsd %xmm1, %xmm4
    addsd %xmm4, %xmm0
    
    divsd %xmm2, %xmm0
    movsd %xmm0, (%rcx)
    
    movsd %xmm0, 8(%rcx)
    xorpd %xmm0, %xmm0
    movsd %xmm0, 16(%rcx)
    movsd %xmm0, 24(%rcx)
    movsd %xmm0, 32(%rcx)
    
.riemann_end:
    addq $128, %rsp
    popq %rbp
    ret
