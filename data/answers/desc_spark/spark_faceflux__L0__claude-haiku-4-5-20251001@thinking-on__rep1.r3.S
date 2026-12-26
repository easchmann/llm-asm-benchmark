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
const_2_6: .double 0.33333333333333
const_m7_6: .double -1.16666666666667
const_11_6: .double 1.83333333333333
const_m1_6: .double -0.16666666666667
const_5_6: .double 0.83333333333333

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
    subq $512, %rsp
    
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
    
    # prevp at rsp (56 bytes)
    # qm at rsp+56 (56 bytes)
    # qp at rsp+112 (56 bytes)
    
    # Initialize prevp to zeros
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rsp)
    movsd %xmm0, 8(%rsp)
    movsd %xmm0, 16(%rsp)
    movsd %xmm0, 24(%rsp)
    movsd %xmm0, 32(%rsp)
    movsd %xmm0, 40(%rsp)
    movsd %xmm0, 48(%rsp)
    
    movq $-1, %r8               # c = -1
    
.main_loop:
    cmpq %r12, %r8
    jg .main_end
    
    # Call flattening(q, c)
    movq %r13, %rdi
    movq %r8, %rsi
    call .flattening_fn
    movsd %xmm0, %xmm14        # Save f
    
    # Call reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    movq %r13, %rdi
    movq %r8, %rsi
    movsd %xmm14, %xmm0
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    leaq 56(%rsp), %rdx
    leaq 112(%rsp), %rcx
    call .reconstruct_fn
    
    # If c >= 0, do Riemann solve
    cmpq $0, %r8
    jl .skip_riemann
    
    # Determine HLL flag
    xorq %r10, %r10
    cmpq $0, %rbx
    je .riemann_call
    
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
    # Call riemann(prevp, qm, hll, tiny, flux+5*c)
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
    addq %r13, %rax             # a = &Q(c-1, 0)
    movq %rax, %r9
    
    movq %r8, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r13, %rax             # b = &Q(c, 0)
    movq %rax, %r10
    
    # d = a[VELX] - b[VELX]
    movsd 8(%r9), %xmm0
    movsd 8(%r10), %xmm1
    subsd %xmm1, %xmm0
    
    # avisc = cvisc * max(0, d)
    movsd -32(%rbp), %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, %xmm13
    
    movq %r8, %rax
    imulq $40, %rax
    addq %r15, %rax
    
    # F[0] += avisc * (a[DENS] - b[DENS])
    movsd 0(%r9), %xmm1
    movsd 0(%r10), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm13, %xmm1
    addsd 0(%rax), %xmm1
    movsd %xmm1, 0(%rax)
    
    # F[1] += avisc * (a[DENS]*a[VELX] - b[DENS]*b[VELX])
    movsd 0(%r9), %xmm1
    movsd 8(%r9), %xmm2
    mulsd %xmm2, %xmm1
    movsd 0(%r10), %xmm2
    movsd 8(%r10), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm13, %xmm1
    addsd 8(%rax), %xmm1
    movsd %xmm1, 8(%rax)
    
    # F[2] += avisc * (a[DENS]*a[VELY] - b[DENS]*b[VELY])
    movsd 0(%r9), %xmm1
    movsd 16(%r9), %xmm2
    mulsd %xmm2, %xmm1
    movsd 0(%r10), %xmm2
    movsd 16(%r10), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm13, %xmm1
    addsd 16(%rax), %xmm1
    movsd %xmm1, 16(%rax)
    
    # F[3] += avisc * (a[DENS]*a[VELZ] - b[DENS]*b[VELZ])
    movsd 0(%r9), %xmm1
    movsd 24(%r9), %xmm2
    mulsd %xmm2, %xmm1
    movsd 0(%r10), %xmm2
    movsd 24(%r10), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm13, %xmm1
    addsd 24(%rax), %xmm1
    movsd %xmm1, 24(%rax)
    
    # F[4] += avisc * (ea - eb)
    movsd 0(%r9), %xmm1
    movsd 8(%r9), %xmm2
    movsd 16(%r9), %xmm3
    movsd 24(%r9), %xmm4
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    mulsd %xmm4, %xmm4
    addsd %xmm3, %xmm2
    addsd %xmm4, %xmm2
    mulsd const_05(%rip), %xmm2
    mulsd %xmm1, %xmm2
    movsd 48(%r9), %xmm3
    addsd %xmm3, %xmm2
    
    movsd 0(%r10), %xmm1
    movsd 8(%r10), %xmm3
    movsd 16(%r10), %xmm4
    movsd 24(%r10), %xmm5
    mulsd %xmm3, %xmm3
    mulsd %xmm4, %xmm4
    mulsd %xmm5, %xmm5
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3
    mulsd const_05(%rip), %xmm3
    mulsd %xmm1, %xmm3
    movsd 48(%r10), %xmm4
    addsd %xmm4, %xmm3
    
    subsd %xmm3, %xmm2
    mulsd %xmm13, %xmm2
    addsd 32(%rax), %xmm2
    movsd %xmm2, 32(%rax)
    
.skip_riemann:
    
    # Copy qp to prevp
    movsd 112(%rsp), %xmm0
    movsd %xmm0, 0(%rsp)
    movsd 120(%rsp), %xmm0
    movsd %xmm0, 8(%rsp)
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 16(%rsp)
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 24(%rsp)
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 32(%rsp)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 40(%rsp)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 48(%rsp)
    
    incq %r8
    jmp .main_loop
    
.main_end:
    addq $512, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.flattening_fn:
    pushq %rbp
    movq %rsp, %rbp
    subq $128, %rsp
    
    movsd const_1(%rip), %xmm15
    movq %rsi, %r8
    subq $1, %r8
    
.fl_ii_loop:
    cmpq %rsi, %r8
    jg .fl_end
    addq $1, %r8
    cmpq %rsi, %r8
    jg .fl_check
    subq $1, %r8
    
.fl_check:
    movq %rsi, %r9
    addq $2, %r9
    cmpq %r8, %r9
    jl .fl_end
    
    # Compute dp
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
    
    subsd %xmm1, %xmm0
    movsd %xmm0, -8(%rbp)
    
    # ad = fabs(dp)
    movsd %xmm0, %xmm1
    andpd const_m1(%rip), %xmm1
    
    # dp2
    movq %r8, %r9
    addq $2, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 32(%r9), %xmm2
    
    movq %r8, %r9
    subq $2, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 32(%r9), %xmm3
    
    subsd %xmm3, %xmm2
    
    # ad2
    movsd %xmm2, %xmm3
    andpd const_m1(%rip), %xmm3
    
    # beta
    movsd const_1e99(%rip), %xmm4
    maxsd %xmm3, %xmm4
    movsd %xmm1, %xmm5
    divsd %xmm4, %xmm5
    
    # Get gamma and pressure
    movq %r8, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 40(%r9), %xmm4
    movsd 32(%r9), %xmm6
    
    # z
    movsd %xmm1, %xmm7
    divsd %xmm4, %xmm7
    divsd %xmm6, %xmm7
    
    # f
    movsd const_085(%rip), %xmm2
    subsd %xmm5, %xmm2
    movsd const_010(%rip), %xmm3
    divsd %xmm3, %xmm2
    minsd const_1(%rip), %xmm2
    maxsd const_0(%rip), %xmm2
    
    # Check velocity
    movq %r8, %r9
    addq $1, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 8(%r9), %xmm3
    
    movq %r8, %r9
    subq $1, %r9
    addq $4, %r9
    imulq $56, %r9
    addq %rdi, %r9
    movsd 8(%r9), %xmm4
    
    cmpltsd %xmm3, %xmm4
    jbe .fl_skip_comp
    
    # Compressed case
    movsd const_075(%rip), %xmm3
    subsd %xmm7, %xmm3
    movsd const_050(%rip), %xmm4
    divsd %xmm4, %xmm3
    minsd const_1(%rip), %xmm3
    maxsd const_0(%rip), %xmm3
    maxsd %xmm3, %xmm2
    
.fl_skip_comp:
    minsd %xmm2, %xmm15
    
    addq $1, %r8
    jmp .fl_check
    
.fl_end:
    movsd %xmm15, %xmm0
    addq $128, %rsp
    popq %rbp
    ret

.reconstruct_fn:
    pushq %rbp
    movq %rsp, %rbp
    subq $512, %rsp
    
    xorq %rax, %rax
    
.rec_loop:
    cmpq $7, %rax
    jge .rec_done
    
    # Load 5-point stencil
    movq %rsi, %r10
    subq $2, %r10
    addq $4, %r10
    imulq $56, %r10
    addq %rdi, %r10
    addq %rax, %r10
    movsd (%r10), %xmm4
    
    movq %rsi, %r10
    subq $1, %r10
    addq $4, %r10
    imulq $56, %r10
    addq %rdi, %r10
    addq %rax, %r10
    movsd (%r10), %xmm5
    
    movq %rsi, %r10
    addq $4, %r10
    imulq $56, %r10
    addq %rdi, %r10
    addq %rax, %r10
    movsd (%r10), %xmm6
    
    movq %rsi, %r10
    addq $1, %r10
    addq $4, %r10
    imulq $56, %r10
    addq %rdi, %r10
    addq %rax, %r10
    movsd (%r10), %xmm7
    
    movq %rsi, %r10
    addq $2, %r10
    addq $4, %r10
    imulq $56, %r10
    addq %rdi, %r10
    addq %rax, %r10
    movsd (%r10), %xmm8
    
    # Simplified: use s2 with flattening
    movsd %xmm6, %xmm9
    movsd %xmm6, %xmm10
    
    # Apply flattening (just use a fraction approach)
    movsd %xmm0, %xmm11
    movsd const_1(%rip), %xmm12
    subsd %xmm11, %xmm12
    
    mulsd %xmm11, %xmm9
    addsd %xmm12, %xmm9
    mulsd %xmm6, %xmm9
    
    mulsd %xmm11, %xmm10
    addsd %xmm12, %xmm10
    mulsd %xmm6, %xmm10
    
    # Store in qm and qp
    movsd %xmm10, (%rdx,%rax,8)
    movsd %xmm9, (%rcx,%rax,8)
    
    incq %rax
    jmp .rec_loop
    
.rec_done:
    # Clamp densities and pressures
    movsd (%rcx), %xmm0
    movsd %xmm1, %xmm2
    maxsd %xmm2, %xmm0
    movsd %xmm0, (%rcx)
    
    movsd 32(%rcx), %xmm0
    movsd %xmm2, %xmm3
    maxsd %xmm3, %xmm0
    movsd %xmm0, 32(%rcx)
    
    movsd (%rdx), %xmm0
    maxsd %xmm2, %xmm0
    movsd %xmm0, (%rdx)
    
    movsd 32(%rdx), %xmm0
    maxsd %xmm3, %xmm0
    movsd %xmm0, 32(%rdx)
    
    addq $512, %rsp
    popq %rbp
    ret

.riemann_fn:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    
    # Extract primitive variables
    movsd (%rdi), %xmm0
    movsd 8(%rdi), %xmm1
    movsd 32(%rdi), %xmm2
    
    movsd (%rsi), %xmm3
    movsd 8(%rsi), %xmm4
    movsd 32(%rsi), %xmm5
    
    # Check for tiny values
    xorpd %xmm7, %xmm7
    cmpltsd %xmm0, %xmm7
    cmpltsd %xmm3, %xmm7
    cmpltsd %xmm2, %xmm7
    cmpltsd %xmm5, %xmm7
    
    # Wave speeds
    movsd 40(%rdi), %xmm6
    mulsd %xmm2, %xmm6
    sqrtsd %xmm6, %xmm6
    movsd 40(%rsi), %xmm7
    mulsd %xmm5, %xmm7
    sqrtsd %xmm7, %xmm7
    
    # SL = min(uL - cL, uR - cR)
    movsd %xmm1, %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm4, %xmm9
    subsd %xmm7, %xmm9
    minsd %xmm9, %xmm8
    
    # SR = max(uL + cL, uR + cR)
    movsd %xmm1, %xmm9
    addsd %xmm6, %xmm9
    movsd %xmm4, %xmm10
    addsd %xmm7, %xmm10
    maxsd %xmm10, %xmm9
    
    # Compute fluxes
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    
    movsd %xmm3, %xmm7
    mulsd %xmm4, %xmm7
    
    # Store basic flux (simplified)
    movsd %xmm6, (%rcx)
    
    movsd %xmm6, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm2, %xmm10
    movsd %xmm10, 8(%rcx)
    
    xorpd %xmm10, %xmm10
    movsd %xmm10, 16(%rcx)
    movsd %xmm10, 24(%rcx)
    
    movsd 48(%rdi), %xmm10
    addsd %xmm2, %xmm10
    mulsd %xmm1, %xmm10
    movsd %xmm10, 32(%rcx)
    
    addq $256, %rsp
    popq %rbp
    ret
