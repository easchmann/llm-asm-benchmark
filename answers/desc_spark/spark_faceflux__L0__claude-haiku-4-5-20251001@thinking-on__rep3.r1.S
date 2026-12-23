.section .text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    subq $400, %rsp
    
    # Store floating point parameters
    movsd %xmm0, 168(%rsp)  # tiny
    movsd %xmm1, 176(%rsp)  # smalldens
    movsd %xmm2, 184(%rsp)  # smallpres
    movsd %xmm3, 192(%rsp)  # cvisc
    
    movq %rdi, %r12         # n
    movq %rsi, %r13         # q
    movq %rdx, %r14         # shock
    movq %rcx, %r15         # hybrid
    movq %r8, %rbx          # flux
    
    movl $-1, %r9d          # c = -1
    
.loop_c:
    cmpl %r12d, %r9d
    jg .end_loop_c
    
    # Initialize flattening to 1.0
    movsd .one(%rip), %xmm4
    
    # Loop ii from c-1 to c+1
    movl %r9d, %r10d
    subl $1, %r10d
    
.loop_ii:
    movl %r9d, %r11d
    addl $2, %r11d
    cmpl %r11d, %r10d
    jg .done_flatten
    
    # Compute flattening components
    # Q(ii+1, PRES) = q[7*(ii+1+4)+4]
    movq %r10, %rax
    addq $5, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%r13,%rax,8), %xmm0
    
    # Q(ii-1, PRES)
    movq %r10, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%r13,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    
    # Q(ii+2, PRES)
    movq %r10, %rax
    addq $6, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%r13,%rax,8), %xmm2
    
    # Q(ii-2, PRES)
    movq %r10, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $7, %rax
    addq $4, %rax
    movsd (%r13,%rax,8), %xmm3
    subsd %xmm3, %xmm2
    
    # ad = |dp|
    movsd %xmm0, %xmm5
    xorpd %xmm7, %xmm7
    cmpsd $2, %xmm5, %xmm7
    movsd %xmm0, %xmm6
    negsd %xmm6
    blendvpd %xmm6, %xmm0
    
    # ad2 = |dp2|
    movsd %xmm2, %xmm5
    xorpd %xmm7, %xmm7
    cmpsd $2, %xmm5, %xmm7
    movsd %xmm2, %xmm6
    negsd %xmm6
    blendvpd %xmm6, %xmm2
    
    # beta = ad / max(ad2, 1e-99)
    movsd .tiny_threshold(%rip), %xmm1
    maxsd %xmm1, %xmm2
    divsd %xmm2, %xmm0
    movsd %xmm0, %xmm1
    
    # z = ad / (gamma * pressure)
    movq %r10, %rax
    addq $4, %rax
    imulq $7, %rax
    movsd 32(%r13,%rax,8), %xmm2
    movsd 40(%r13,%rax,8), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm0, %xmm0
    divsd %xmm2, %xmm0
    movsd %xmm0, %xmm6
    
    # f = (0.85 - beta) / 0.1
    movsd .float_085(%rip), %xmm2
    subsd %xmm1, %xmm2
    movsd .float_01(%rip), %xmm3
    divsd %xmm3, %xmm2
    
    # f = max(0, min(f, 1))
    xorpd %xmm3, %xmm3
    maxsd %xmm3, %xmm2
    movsd .one(%rip), %xmm3
    minsd %xmm3, %xmm2
    
    # Check velocity condition
    movq %r10, %rax
    addq $5, %rax
    imulq $7, %rax
    addq $1, %rax
    movsd (%r13,%rax,8), %xmm3
    
    movq %r10, %rax
    addq $3, %rax
    imulq $7, %rax
    addq $1, %rax
    movsd (%r13,%rax,8), %xmm5
    
    ucomisd %xmm5, %xmm3
    jae .vel_not_decreasing
    
    # Velocity is decreasing
    movsd .float_075(%rip), %xmm3
    subsd %xmm6, %xmm3
    movsd .float_05(%rip), %xmm5
    divsd %xmm5, %xmm3
    movsd .one(%rip), %xmm5
    minsd %xmm5, %xmm3
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm3
    maxsd %xmm3, %xmm2
    jmp .flatten_cont
    
.vel_not_decreasing:
    movsd .one(%rip), %xmm2
    
.flatten_cont:
    minsd %xmm2, %xmm4
    incl %r10d
    jmp .loop_ii
    
.done_flatten:
    
    # Reconstruct for all 7 variables
    xorl %ecx, %ecx
    
.loop_v:
    cmpl $7, %ecx
    jge .done_reconstruct
    
    # Get stencil values s0-s4 for variable v
    movq %r9, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rcx, %rax
    movsd (%r13,%rax,8), %xmm0
    
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rcx, %rax
    movsd (%r13,%rax,8), %xmm1
    
    movq %r9, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rcx, %rax
    movsd (%r13,%rax,8), %xmm2
    
    movq %r9, %rax
    addq $5, %rax
    imulq $7, %rax
    addq %rcx, %rax
    movsd (%r13,%rax,8), %xmm3
    
    movq %r9, %rax
    addq $6, %rax
    imulq $7, %rax
    addq %rcx, %rax
    movsd (%r13,%rax,8), %xmm5
    
    # Compute smoothness indicators b1, b2, b3
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm2, %xmm7
    
    movsd %xmm0, %xmm8
    movsd %xmm1, %xmm9
    mulsd .four(%rip), %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    addsd %xmm2, %xmm8
    
    movsd %xmm7, %xmm6
    mulsd %xmm6, %xmm6
    movsd %xmm8, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .coeff_b1a(%rip), %xmm6
    mulsd .coeff_b1b(%rip), %xmm9
    addsd %xmm9, %xmm6
    movsd %xmm6, 200(%rsp)
    
    # b2
    movsd %xmm1, %xmm6
    movsd %xmm2, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm3, %xmm6
    
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    
    movsd %xmm6, %xmm8
    mulsd %xmm8, %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .coeff_b1a(%rip), %xmm8
    mulsd .coeff_b1b(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, 208(%rsp)
    
    # b3
    movsd %xmm2, %xmm6
    movsd %xmm3, %xmm7
    addsd %xmm7, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm5, %xmm6
    
    movsd %xmm2, %xmm7
    mulsd .three(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .four(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm5, %xmm7
    
    movsd %xmm6, %xmm8
    mulsd %xmm8, %xmm8
    movsd %xmm7, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .coeff_b1a(%rip), %xmm8
    mulsd .coeff_b1b(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, 216(%rsp)
    
    # Compute tau
    movsd 200(%rsp), %xmm6
    movsd 216(%rsp), %xmm7
    subsd %xmm7, %xmm6
    movsd %xmm6, %xmm7
    xorpd %xmm8, %xmm8
    cmpsd $2, %xmm7, %xmm8
    movsd %xmm6, %xmm9
    negsd %xmm9
    blendvpd %xmm9, %xmm6
    
    # Compute normalized weights
    movsd 200(%rsp), %xmm7
    movsd .epsilon(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    divsd %xmm7, %xmm8
    movsd .one(%rip), %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm7, %xmm8
    mulsd .coeff_a1(%rip), %xmm8
    movsd %xmm8, 224(%rsp)
    
    movsd 208(%rsp), %xmm7
    movsd .epsilon(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    divsd %xmm7, %xmm8
    movsd .one(%rip), %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm7, %xmm8
    mulsd .coeff_a2(%rip), %xmm8
    movsd %xmm8, 232(%rsp)
    
    movsd 216(%rsp), %xmm7
    movsd .epsilon(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm6, %xmm8
    divsd %xmm7, %xmm8
    movsd .one(%rip), %xmm7
    addsd %xmm8, %xmm7
    movsd %xmm7, %xmm8
    mulsd .coeff_a3(%rip), %xmm8
    movsd %xmm8, 240(%rsp)
    
    movsd 224(%rsp), %xmm8
    movsd 232(%rsp), %xmm9
    addsd %xmm9, %xmm8
    movsd 240(%rsp), %xmm9
    addsd %xmm9, %xmm8
    
    # Compute inverse of weights sum
    movsd .one(%rip), %xmm7
    divsd %xmm8, %xmm7
    
    # Compute up
    movsd 224(%rsp), %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm0, %xmm6
    mulsd .coeff_p1_0(%rip), %xmm6
    addsd %xmm1, %xmm6
    mulsd .coeff_p1_1(%rip), %xmm6
    addsd %xmm2, %xmm6
    mulsd .coeff_p1_2(%rip), %xmm6
    mulsd %xmm8, %xmm6
    
    movsd 232(%rsp), %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm1, %xmm9
    mulsd .coeff_p2_0(%rip), %xmm9
    addsd %xmm2, %xmm9
    mulsd .coeff_p2_1(%rip), %xmm9
    addsd %xmm3, %xmm9
    mulsd .coeff_p2_2(%rip), %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm6
    
    movsd 240(%rsp), %xmm8
    mulsd %xmm7, %xmm8
    movsd %xmm2, %xmm9
    mulsd .coeff_p3_0(%rip), %xmm9
    addsd %xmm3, %xmm9
    mulsd .coeff_p3_1(%rip), %xmm9
    addsd %xmm5, %xmm9
    mulsd .coeff_p3_2(%rip), %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm6
    
    # Apply flattening: up = f*up + (1-f)*s2
    movsd %xmm6, %xmm8
    subsd %xmm2, %xmm8
    mulsd %xmm4, %xmm8
    movsd .one(%rip), %xmm9
    subsd %xmm4, %xmm9
    mulsd %xmm9, %xmm2
    addsd %xmm2, %xmm8
    movsd %xmm8, 112(%rsp,%rcx,8)
    
    # Compute um
    movsd 224(%rsp), %xmm8
    mulsd %xmm7, %xmm8
    mulsd .coeff_a3(%rip), %xmm8
    movsd %xmm0, %xmm6
    mulsd .coeff_p1_0(%rip), %xmm6
    addsd %xmm1, %xmm6
    mulsd .coeff_p1_1(%rip), %xmm6
    addsd %xmm2, %xmm6
    mulsd .coeff_p1_2(%rip), %xmm6
    mulsd %xmm8, %xmm6
    
    movsd 232(%rsp), %xmm8
    mulsd %xmm7, %xmm8
    mulsd .coeff_a2(%rip), %xmm8
    movsd %xmm1, %xmm9
    mulsd .coeff_p2_0(%rip), %xmm9
    addsd %xmm2, %xmm9
    mulsd .coeff_p2_1(%rip), %xmm9
    addsd %xmm3, %xmm9
    mulsd .coeff_p2_2(%rip), %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm6
    
    movsd 240(%rsp), %xmm8
    mulsd %xmm7, %xmm8
    mulsd .coeff_a1(%rip), %xmm8
    movsd %xmm2, %xmm9
    mulsd .coeff_p3_0(%rip), %xmm9
    addsd %xmm3, %xmm9
    mulsd .coeff_p3_1(%rip), %xmm9
    addsd %xmm5, %xmm9
    mulsd .coeff_p3_2(%rip), %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm6
    
    # Apply flattening
    movsd %xmm6, %xmm8
    movsd 112(%rsp,%rcx,8), %xmm9
    subsd %xmm9, %xmm8
    movsd .one(%rip), %xmm9
    subsd %xmm4, %xmm9
    mulsd %xmm9, %xmm8
    
    movsd 112(%rsp,%rcx,8), %xmm9
    subsd %xmm8, %xmm9
    
    movsd %xmm9, 56(%rsp,%rcx,8)
    
    incl %ecx
    jmp .loop_v
    
.done_reconstruct:
    
    # Apply density and pressure floors
    movsd 112(%rsp), %xmm0
    movsd 176(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 112(%rsp)
    
    movsd 112(%rsp,%rcx,8), %xmm0
    movsd 184(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 112(%rsp,%rcx,8)
    
    movsd 56(%rsp), %xmm0
    movsd 176(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp)
    
    movsd 56(%rsp,%rcx,8), %xmm0
    movsd 184(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 56(%rsp,%rcx,8)
    
    cmpl $0, %r9d
    jl .skip_riemann
    
    # Get left and right states
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    
    movsd (%r13,%rax,8), %xmm0
    movsd 8(%r13,%rax,8), %xmm1
    movsd 32(%r13,%rax,8), %xmm2
    movsd 40(%r13,%rax,8), %xmm3
    
    movsd 56(%rsp), %xmm5
    movsd 56(%rsp,0x28), %xmm6
    
    # Speed of sound cL
    movsd %xmm3, %xmm8
    mulsd %xmm2, %xmm8
    divsd %xmm0, %xmm8
    sqrtsd %xmm8, %xmm8
    
    # Speed of sound cR
    movsd 56(%rsp,0x28), %xmm9
    movsd 56(%rsp,0x20), %xmm10
    mulsd %xmm10, %xmm9
    movsd 56(%rsp), %xmm10
    divsd %xmm10, %xmm9
    sqrtsd %xmm9, %xmm9
    
    # Wave speeds SL, SR
    movsd %xmm1, %xmm10
    subsd %xmm8, %xmm10
    movsd 56(%rsp,0x8), %xmm11
    subsd %xmm9, %xmm11
    minsd %xmm11, %xmm10
    
    movsd %xmm1, %xmm11
    addsd %xmm8, %xmm11
    movsd 56(%rsp,0x8), %xmm12
    addsd %xmm9, %xmm12
    maxsd %xmm12, %xmm11
    
    # Simple HLL flux
    movq %r9, %rax
    imulq $5, %rax
    
    # Mass flux = rho * u
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    movsd %xmm13, (%rbx,%rax,8)
    
    # x-momentum flux
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    movsd %xmm13, %xmm14
    mulsd %xmm1, %xmm14
    addsd %xmm2, %xmm14
    mulsd %xmm13, %xmm14
    movsd %xmm14, 8(%rbx,%rax,8)
    
    # y-momentum flux
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    movsd 16(%r13,%rax,8), %xmm14
    mulsd %xmm13, %xmm14
    movq %r9, %rax
    imulq $5, %rax
    movsd %xmm14, 16(%rbx,%rax,8)
    
    # z-momentum flux
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    movsd 24(%r13,%rax,8), %xmm14
    mulsd %xmm13, %xmm14
    movq %r9, %rax
    imulq $5, %rax
    movsd %xmm14, 24(%rbx,%rax,8)
    
    # Energy flux
    movsd %xmm0, %xmm13
    movsd %xmm1, %xmm14
    mulsd %xmm14, %xmm14
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    movsd 16(%r13,%rax,8), %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    movsd 24(%r13,%rax,8), %xmm15
    mulsd %xmm15, %xmm15
    addsd %xmm15, %xmm14
    mulsd .half(%rip), %xmm14
    mulsd %xmm13, %xmm14
    movq %r9, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    movsd 48(%r13,%rax,8), %xmm13
    addsd %xmm13, %xmm14
    movsd %xmm1, %xmm13
    mulsd %xmm14, %xmm13
    addsd %xmm2, %xmm13
    movq %r9, %rax
    imulq $5, %rax
    movsd %xmm13, 32(%rbx,%rax,8)
    
    # Apply artificial viscosity
    movq %r9, %rax
    addq $5, %rax
    imulq $7, %rax
    movsd 8(%r13,%rax,8), %xmm0
    
    movq %r9, %rax
    addq $3, %rax
    imulq $7, %rax
    movsd 8(%r13,%rax,8), %xmm1
    
    subsd %xmm1, %xmm0
    negsd %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    
    movsd 192(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    
    movq %r9, %rax
    addq $5, %rax
    imulq $7, %rax
    movsd (%r13,%rax,8), %xmm0
    
    movq %r9, %rax
    addq $3, %rax
    imulq $7, %rax
    movsd (%r13,%rax,8), %xmm1
    
    subsd %xmm1, %xmm0
    mulsd %xmm2, %xmm0
    
    movq %r9, %rax
    imulq $5, %rax
    movsd (%rbx,%rax,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rbx,%rax,8)
    
.skip_riemann:
    
    # Copy qp to prevp
    movl $0, %ecx
.copy_prevp:
    cmpl $7, %ecx
    jge .end_copy_prevp
    movsd 112(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rsp,%rcx,8)
    incl %ecx
    jmp .copy_prevp
    
.end_copy_prevp:
    
    incl %r9d
    jmp .loop_c
    
.end_loop_c:
    addq $400, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.one:              .double 1.0
.zero:             .double 0.0
.half:             .double 0.5
.three:            .double 3.0
.four:             .double 4.0
.tiny_threshold:   .double 1e-99
.float_085:        .double 0.85
.float_075:        .double 0.75
.float_01:         .double 0.1
.float_05:         .double 0.5
.epsilon:          .double 1e-36
.coeff_b1a:        .double 1.08333333333
.coeff_b1b:        .double 0.25
.coeff_a1:         .double 0.1
.coeff_a2:         .double 0.6
.coeff_a3:         .double 0.3
.coeff_p1_0:       .double 0.33333333333
.coeff_p1_1:       .double -1.16666666667
.coeff_p1_2:       .double 1.83333333333
.coeff_p2_0:       .double -0.16666666667
.coeff_p2_1:       .double 0.83333333333
.coeff_p2_2:       .double 0.33333333333
.coeff_p3_0:       .double 0.33333333333
.coeff_p3_1:       .double 0.83333333333
.coeff_p3_2:       .double -0.16666666667
