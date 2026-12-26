.text
.globl spark_faceflux
spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $576, %rsp
    
    # Save parameters
    movq %rdi, %r10        # n
    movq %rsi, %r11        # q
    movq %rdx, %r12        # shock
    movq %rcx, %r13        # hybrid
    movq 16(%rbp), %r14    # flux
    
    # Save XMM parameters on stack at negative offsets from rbp
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    movq $-1, %r15         # c = -1
    
.main_loop:
    cmpq %r10, %r15
    jg .main_loop_exit
    
    # Flattening computation
    movsd .one(%rip), %xmm4  # m = 1.0
    movq $-1, %r8            # ii offset = -1
    
.flatten_ii_loop:
    cmpq $2, %r8
    jg .flatten_done
    
    movq %r15, %rax
    addq %r8, %rax           # ii = c + offset
    
    # Q(ii+1, PRES) - Q(ii-1, PRES)
    movq %rax, %rcx
    addq $5, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%r11,%rcx,1), %xmm5
    
    movq %rax, %rcx
    addq $3, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%r11,%rcx,1), %xmm6
    
    subsd %xmm6, %xmm5      # dp
    
    # Q(ii+2, PRES) - Q(ii-2, PRES)
    movq %rax, %rcx
    addq $6, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%r11,%rcx,1), %xmm7
    
    movq %rax, %rcx
    addq $2, %rcx
    imulq $7, %rcx
    addq $4, %rcx
    movsd (%r11,%rcx,1), %xmm8
    
    subsd %xmm8, %xmm7      # dp2
    
    # ad = |dp|
    movsd %xmm5, %xmm9
    xorpd %xmm10, %xmm10
    cmpsd $1, %xmm9, %xmm10
    movsd %xmm5, %xmm11
    andpd %xmm10, %xmm11
    orpd %xmm11, %xmm9      # ad = |dp|
    
    # ad2 = |dp2|
    movsd %xmm7, %xmm10
    xorpd %xmm11, %xmm11
    cmpsd $1, %xmm10, %xmm11
    movsd %xmm7, %xmm12
    andpd %xmm11, %xmm12
    orpd %xmm12, %xmm10     # ad2 = |dp2|
    
    # beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99)
    movsd .tiny_beta(%rip), %xmm11
    maxsd %xmm11, %xmm10
    movsd %xmm9, %xmm12
    divsd %xmm10, %xmm12    # beta
    
    # Q(ii, GAMC) and Q(ii, PRES)
    movq %rax, %rcx
    addq $4, %rcx
    imulq $7, %rcx
    movsd 40(%r11,%rcx,1), %xmm11  # Q(ii, GAMC)
    movsd 32(%r11,%rcx,1), %xmm13  # Q(ii, PRES)
    
    # z = ad / (gamma * p)
    movsd %xmm11, %xmm14
    mulsd %xmm13, %xmm14
    movsd %xmm9, %xmm15
    divsd %xmm14, %xmm15    # z
    
    # f = (0.85 - beta) / 0.1
    movsd .const_085(%rip), %xmm14
    subsd %xmm12, %xmm14
    movsd .const_01(%rip), %xmm16
    divsd %xmm16, %xmm14
    
    # Clamp f to [0, 1]
    xorpd %xmm16, %xmm16
    maxsd %xmm16, %xmm14
    movsd .one(%rip), %xmm16
    minsd %xmm16, %xmm14
    
    # Check if Q(ii+1, VELX) < Q(ii-1, VELX)
    movq %rax, %rcx
    addq $5, %rcx
    imulq $7, %rcx
    addq $1, %rcx
    movsd (%r11,%rcx,1), %xmm16
    
    movq %rax, %rcx
    addq $3, %rcx
    imulq $7, %rcx
    addq $1, %rcx
    movsd (%r11,%rcx,1), %xmm17
    
    comisd %xmm17, %xmm16
    jae .flatten_else
    
    # fz = (0.75 - z) / 0.5
    movsd .const_075(%rip), %xmm16
    subsd %xmm15, %xmm16
    movsd .const_05(%rip), %xmm17
    divsd %xmm17, %xmm16
    
    # Clamp fz to [0, 1]
    xorpd %xmm17, %xmm17
    maxsd %xmm17, %xmm16
    movsd .one(%rip), %xmm17
    minsd %xmm17, %xmm16
    
    # f = max(f, fz)
    maxsd %xmm16, %xmm14
    jmp .flatten_check_min
    
.flatten_else:
    movsd .one(%rip), %xmm14
    
.flatten_check_min:
    minsd %xmm14, %xmm4     # m = min(m, f)
    
    incq %r8
    jmp .flatten_ii_loop
    
.flatten_done:
    # xmm4 contains flattening coefficient
    
    # Reconstruct computation
    xorq %r8, %r8           # v = 0
    
.reconstruct_loop:
    cmpq $7, %r8
    jge .reconstruct_done
    
    # Get stencil values s0, s1, s2, s3, s4
    movq %r15, %rax
    subq $2, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %r8, %rax
    movsd (%r11,%rax,1), %xmm5  # s0
    
    movq %r15, %rax
    subq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %r8, %rax
    movsd (%r11,%rax,1), %xmm6  # s1
    
    movq %r15, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %r8, %rax
    movsd (%r11,%rax,1), %xmm7  # s2
    
    movq %r15, %rax
    addq $1, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %r8, %rax
    movsd (%r11,%rax,1), %xmm8  # s3
    
    movq %r15, %rax
    addq $2, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %r8, %rax
    movsd (%r11,%rax,1), %xmm9  # s4
    
    # Compute smoothness indicators b1, b2, b3
    # b1: t = s0 - 2*s1 + s2
    movsd %xmm5, %xmm10
    movsd %xmm6, %xmm11
    addsd %xmm11, %xmm11
    subsd %xmm10, %xmm11
    addsd %xmm7, %xmm11    # t
    
    # u = s0 - 4*s1 + 3*s2
    movsd %xmm5, %xmm10
    movsd %xmm6, %xmm12
    mulsd .four(%rip), %xmm12
    subsd %xmm12, %xmm10
    movsd %xmm7, %xmm12
    mulsd .three(%rip), %xmm12
    addsd %xmm12, %xmm10   # u
    
    # b1 = 13/12 * t^2 + 1/4 * u^2
    movsd %xmm11, %xmm13
    mulsd %xmm13, %xmm13
    mulsd .thirteen_12(%rip), %xmm13
    movsd %xmm10, %xmm12
    mulsd %xmm12, %xmm12
    mulsd .const_025(%rip), %xmm12
    addsd %xmm12, %xmm13   # b1
    
    # b2: t = s1 - 2*s2 + s3
    movsd %xmm6, %xmm10
    movsd %xmm7, %xmm11
    addsd %xmm11, %xmm11
    subsd %xmm11, %xmm10
    addsd %xmm8, %xmm10    # t
    
    # u = s1 - s3
    movsd %xmm6, %xmm11
    subsd %xmm8, %xmm11    # u
    
    movsd %xmm10, %xmm12
    mulsd %xmm12, %xmm12
    mulsd .thirteen_12(%rip), %xmm12
    movsd %xmm11, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .const_025(%rip), %xmm10
    addsd %xmm10, %xmm12   # b2
    
    # b3: t = s2 - 2*s3 + s4
    movsd %xmm7, %xmm10
    movsd %xmm8, %xmm11
    addsd %xmm11, %xmm11
    subsd %xmm11, %xmm10
    addsd %xmm9, %xmm10    # t
    
    # u = 3*s2 - 4*s3 + s4
    movsd %xmm7, %xmm11
    mulsd .three(%rip), %xmm11
    movsd %xmm8, %xmm14
    mulsd .four(%rip), %xmm14
    subsd %xmm14, %xmm11
    addsd %xmm9, %xmm11    # u
    
    movsd %xmm10, %xmm14
    mulsd %xmm14, %xmm14
    mulsd .thirteen_12(%rip), %xmm14
    movsd %xmm11, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .const_025(%rip), %xmm10
    addsd %xmm10, %xmm14   # b3
    
    # tau = |b1 - b3|
    movsd %xmm13, %xmm10
    subsd %xmm14, %xmm10
    movsd %xmm10, %xmm11
    xorpd %xmm15, %xmm15
    cmpsd $1, %xmm11, %xmm15
    movsd %xmm10, %xmm16
    andpd %xmm15, %xmm16
    orpd %xmm16, %xmm10    # tau = |b1 - b3|
    
    # Normalize b values: b = 1 + tau / (b + 1e-36)
    movsd .tiny_b(%rip), %xmm11
    
    movsd %xmm13, %xmm15
    addsd %xmm11, %xmm15
    movsd %xmm10, %xmm16
    divsd %xmm15, %xmm16
    addsd .one(%rip), %xmm16  # b1 normalized
    
    movsd %xmm12, %xmm15
    addsd %xmm11, %xmm15
    movsd %xmm10, %xmm17
    divsd %xmm15, %xmm17
    addsd .one(%rip), %xmm17  # b2 normalized
    
    movsd %xmm14, %xmm15
    addsd %xmm11, %xmm15
    movsd %xmm10, %xmm19
    divsd %xmm15, %xmm19
    addsd .one(%rip), %xmm19  # b3 normalized
    
    # Weights for p stencil: a1=0.1*b1, a2=0.6*b2, a3=0.3*b3
    movsd %xmm16, %xmm10
    mulsd .const_01(%rip), %xmm10  # a1
    
    movsd %xmm17, %xmm11
    mulsd .const_06(%rip), %xmm11  # a2
    
    movsd %xmm19, %xmm15
    mulsd .const_03(%rip), %xmm15  # a3
    
    movsd %xmm10, %xmm20
    addsd %xmm11, %xmm20
    addsd %xmm15, %xmm20   # sum_a
    
    movsd .one(%rip), %xmm21
    divsd %xmm20, %xmm21   # inv
    
    # up stencil1: 2/6*s0 - 7/6*s1 + 11/6*s2
    movsd %xmm5, %xmm22
    mulsd .two_6(%rip), %xmm22
    movsd %xmm6, %xmm23
    mulsd .neg_seven_6(%rip), %xmm23
    addsd %xmm23, %xmm22
    movsd %xmm7, %xmm23
    mulsd .eleven_6(%rip), %xmm23
    addsd %xmm23, %xmm22
    
    mulsd %xmm10, %xmm22
    mulsd %xmm21, %xmm22   # term1
    
    # up stencil2: -1/6*s1 + 5/6*s2 + 2/6*s3
    movsd %xmm6, %xmm23
    mulsd .neg_one_6(%rip), %xmm23
    movsd %xmm7, %xmm24
    mulsd .five_6(%rip), %xmm24
    addsd %xmm24, %xmm23
    movsd %xmm8, %xmm24
    mulsd .two_6(%rip), %xmm24
    addsd %xmm24, %xmm23
    
    mulsd %xmm11, %xmm23
    mulsd %xmm21, %xmm23   # term2
    addsd %xmm23, %xmm22
    
    # up stencil3: 2/6*s2 + 5/6*s3 - 1/6*s4
    movsd %xmm7, %xmm23
    mulsd .two_6(%rip), %xmm23
    movsd %xmm8, %xmm24
    mulsd .five_6(%rip), %xmm24
    addsd %xmm24, %xmm23
    movsd %xmm9, %xmm24
    mulsd .neg_one_6(%rip), %xmm24
    addsd %xmm24, %xmm23
    
    mulsd %xmm15, %xmm23
    mulsd %xmm21, %xmm23   # term3
    addsd %xmm23, %xmm22   # up
    
    # up = f * up + (1-f) * s2
    movsd .one(%rip), %xmm23
    subsd %xmm4, %xmm23
    movsd %xmm23, %xmm24
    mulsd %xmm7, %xmm24    # (1-f)*s2
    
    movsd %xmm4, %xmm23
    mulsd %xmm22, %xmm23   # f*up
    addsd %xmm24, %xmm23   # up final
    
    # Store up in qp[v]
    movsd %xmm23, 112(%rsp,%r8,8)
    
    # um stencil: weights a1=0.3*b1, a2=0.6*b2, a3=0.1*b3
    movsd %xmm16, %xmm10
    mulsd .const_03(%rip), %xmm10
    
    movsd %xmm17, %xmm11
    mulsd .const_06(%rip), %xmm11
    
    movsd %xmm19, %xmm15
    mulsd .const_01(%rip), %xmm15
    
    movsd %xmm10, %xmm20
    addsd %xmm11, %xmm20
    addsd %xmm15, %xmm20
    
    movsd .one(%rip), %xmm21
    divsd %xmm20, %xmm21
    
    # um stencil1: -1/6*s0 + 5/6*s1 + 2/6*s2
    movsd %xmm5, %xmm22
    mulsd .neg_one_6(%rip), %xmm22
    movsd %xmm6, %xmm23
    mulsd .five_6(%rip), %xmm23
    addsd %xmm23, %xmm22
    movsd %xmm7, %xmm23
    mulsd .two_6(%rip), %xmm23
    addsd %xmm23, %xmm22
    
    mulsd %xmm10, %xmm22
    mulsd %xmm21, %xmm22
    
    # um stencil2: 2/6*s1 + 5/6*s2 - 1/6*s3
    movsd %xmm6, %xmm23
    mulsd .two_6(%rip), %xmm23
    movsd %xmm7, %xmm24
    mulsd .five_6(%rip), %xmm24
    addsd %xmm24, %xmm23
    movsd %xmm8, %xmm24
    mulsd .neg_one_6(%rip), %xmm24
    addsd %xmm24, %xmm23
    
    mulsd %xmm11, %xmm23
    mulsd %xmm21, %xmm23
    addsd %xmm23, %xmm22
    
    # um stencil3: 11/6*s2 - 7/6*s3 + 2/6*s4
    movsd %xmm7, %xmm23
    mulsd .eleven_6(%rip), %xmm23
    movsd %xmm8, %xmm24
    mulsd .neg_seven_6(%rip), %xmm24
    addsd %xmm24, %xmm23
    movsd %xmm9, %xmm24
    mulsd .two_6(%rip), %xmm24
    addsd %xmm24, %xmm23
    
    mulsd %xmm15, %xmm23
    mulsd %xmm21, %xmm23
    addsd %xmm23, %xmm22   # um
    
    # um = f * um + (1-f) * s2
    movsd .one(%rip), %xmm23
    subsd %xmm4, %xmm23
    movsd %xmm23, %xmm24
    mulsd %xmm7, %xmm24
    
    movsd %xmm4, %xmm23
    mulsd %xmm22, %xmm23
    addsd %xmm24, %xmm23   # um final
    
    # Store um in qm[v]
    movsd %xmm23, 56(%rsp,%r8,8)
    
    # Monotonicity check
    movsd 112(%rsp,%r8,8), %xmm22
    movsd 56(%rsp,%r8,8), %xmm23
    
    movsd %xmm22, %xmm24
    subsd %xmm7, %xmm24    # up - s2
    
    movsd %xmm7, %xmm25
    subsd %xmm23, %xmm25   # s2 - um
    
    mulsd %xmm25, %xmm24   # product
    
    xorpd %xmm25, %xmm25
    cmpsd $2, %xmm25, %xmm24
    jbe .monoton_ok
    
    # Set up = um = s2
    movsd %xmm7, 112(%rsp,%r8,8)
    movsd %xmm7, 56(%rsp,%r8,8)
    
.monoton_ok:
    incq %r8
    jmp .reconstruct_loop
    
.reconstruct_done:
    # Enforce minimum densities and pressures
    movsd (%rsp,112), %xmm10
    movsd -16(%rbp), %xmm11
    maxsd %xmm11, %xmm10
    movsd %xmm10, (%rsp,112)
    
    movsd 32(%rsp,112), %xmm10
    movsd -24(%rbp), %xmm11
    maxsd %xmm11, %xmm10
    movsd %xmm10, 32(%rsp,112)
    
    movsd 56(%rsp), %xmm10
    movsd -16(%rbp), %xmm11
    maxsd %xmm11, %xmm10
    movsd %xmm10, 56(%rsp)
    
    movsd 88(%rsp), %xmm10
    movsd -24(%rbp), %xmm11
    maxsd %xmm11, %xmm10
    movsd %xmm10, 88(%rsp)
    
    # Riemann solver (if c >= 0)
    cmpq $0, %r15
    jl .skip_riemann
    
    # Simplified riemann and viscous flux
    movq %r15, %rax
    imulq $5, %rax
    addq %r14, %rax        # flux pointer for face c
    
    # For now, just zero out flux (placeholder)
    xorpd %xmm0, %xmm0
    movq $0, %rcx
.zero_flux_loop:
    cmpq $5, %rcx
    jge .skip_riemann
    movsd %xmm0, (%rax,%rcx,8)
    incq %rcx
    jmp .zero_flux_loop
    
.skip_riemann:
    
    # Copy qp to prevp
    xorq %rcx, %rcx
.copy_prevp:
    cmpq $7, %rcx
    jge .main_loop_continue
    movsd 112(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rsp,%rcx,8)
    incq %rcx
    jmp .copy_prevp
    
.main_loop_continue:
    incq %r15
    jmp .main_loop
    
.main_loop_exit:
    addq $576, %rsp
    popq %rbp
    retq

.rodata
.align 8
.one: .double 1.0
.half: .double 0.5
.three: .double 3.0
.four: .double 4.0
.tiny_beta: .double 1e-99
.tiny_b: .double 1e-36
.const_01: .double 0.1
.const_025: .double 0.25
.const_03: .double 0.3
.const_05: .double 0.5
.const_06: .double 0.6
.const_075: .double 0.75
.const_085: .double 0.85
.thirteen_12: .double 1.08333333
.two_6: .double 0.33333333
.neg_one_6: .double -0.16666667
.five_6: .double 0.83333333
.eleven_6: .double 1.83333333
.neg_seven_6: .double -1.16666667
