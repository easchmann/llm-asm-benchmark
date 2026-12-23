.text
.globl ni_faceflux

ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $1024, %rsp
    
    movq %rdi, %r13          # n
    movq %rsi, %r14          # q
    movq %rdx, %r15          # shock
    movl %ecx, %r12d         # hybrid
    movq %r8, %rbx           # flux
    
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Allocate flattening array
    movq %r13, %rax
    addq $2, %rax
    shlq $3, %rax
    subq %rax, %rsp
    movq %rsp, %r11          # flattening array
    
    # Step 1: Compute flattening coefficients for c = -1 to n
    movq $-1, %r9            # c
.flatten_loop:
    cmpq %r13, %r9
    jg .flatten_done
    
    movq %r9, %rax
    addq $1, %rax
    imulq $56, %rax
    addq %r14, %rax
    movsd 32(%rax), %xmm5    # p[c-1]
    
    movq %r9, %rax
    addq $2, %rax
    imulq $56, %rax
    addq %r14, %rax
    movsd 8(%rax), %xmm7     # u[c]
    movsd 32(%rax), %xmm4    # p[c]
    movsd 40(%rax), %xmm2    # gamma[c]
    
    movq %r9, %rax
    addq $3, %rax
    imulq $56, %rax
    addq %r14, %rax
    movsd 8(%rax), %xmm1     # u[c+1]
    movsd 32(%rax), %xmm6    # p[c+1]
    
    movq %r9, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %r14, %rax
    movsd 32(%rax), %xmm8    # p[c+2]
    
    movq %r9, %rax
    addq $0, %rax
    imulq $56, %rax
    addq %r14, %rax
    movsd 32(%rax), %xmm9    # p[c-2]
    
    movsd %xmm6, %xmm10
    subsd %xmm5, %xmm10      # d = p[c+1] - p[c-1]
    
    movsd %xmm10, %xmm11
    movsd %xmm10, -40(%rbp)
    mulsd %xmm11, %xmm11
    sqrtsd %xmm11, %xmm11    # abs(d)
    movsd %xmm11, %xmm10
    
    movsd %xmm8, %xmm11
    subsd %xmm9, %xmm11      # d_wide = p[c+2] - p[c-2]
    movsd %xmm11, %xmm11
    mulsd %xmm11, %xmm11
    sqrtsd %xmm11, %xmm11    # abs(d_wide)
    
    movsd 1.0e-99, %xmm12    # 1e-99
    maxsd %xmm11, %xmm12
    divsd %xmm12, %xmm10     # b = d / d_wide
    
    movsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0
    movsd -40(%rbp), %xmm11
    mulsd %xmm11, %xmm11
    sqrtsd %xmm11, %xmm11
    divsd %xmm0, %xmm11      # z = abs(d) / (gamma * p[c])
    movsd %xmm11, %xmm3
    
    movsd 1.0, %xmm0
    
    ucomisd %xmm7, %xmm1
    jae .no_flatten
    
    movsd 0.85, %xmm11
    subsd %xmm10, %xmm11
    divsd 0.1, %xmm11
    xorpd %xmm12, %xmm12
    maxsd %xmm12, %xmm11
    movsd 1.0, %xmm12
    minsd %xmm12, %xmm11
    
    movsd 0.75, %xmm12
    subsd %xmm3, %xmm12
    divsd 0.5, %xmm12
    movsd 1.0, %xmm13
    minsd %xmm13, %xmm12
    
    maxsd %xmm12, %xmm11
    movsd 1.0, %xmm12
    minsd %xmm12, %xmm11
    movsd %xmm11, %xmm0
    
.no_flatten:
    movq %r9, %rax
    addq $1, %rax
    movsd %xmm0, (%r11,%rax,8)
    
    incq %r9
    jmp .flatten_loop
    
.flatten_done:
    xorq %r9, %r9            # f = 0
    
.face_loop:
    cmpq %r13, %r9
    jg .done
    
    movq %r9, %rax
    subq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    addq %r14, %rax
    
    movsd 0(%rax), %xmm0     # rho_L
    movsd 8(%rax), %xmm1     # u_L
    movsd 16(%rax), %xmm2    # v_L
    movsd 24(%rax), %xmm3    # w_L
    movsd 32(%rax), %xmm4    # p_L
    movsd 40(%rax), %xmm5    # gamma_L
    movsd 48(%rax), %xmm6    # e_L
    
    movsd %xmm0, -40(%rbp)
    movsd %xmm1, -48(%rbp)
    movsd %xmm2, -56(%rbp)
    movsd %xmm3, -64(%rbp)
    movsd %xmm4, -72(%rbp)
    movsd %xmm5, -80(%rbp)
    movsd %xmm6, -88(%rbp)
    
    movq %r9, %rax
    addq $3, %rax
    imulq $56, %rax
    addq %r14, %rax
    
    movsd 0(%rax), %xmm7     # rho_R
    movsd 8(%rax), %xmm8     # u_R
    movsd 16(%rax), %xmm9    # v_R
    movsd 24(%rax), %xmm10   # w_R
    movsd 32(%rax), %xmm11   # p_R
    movsd 40(%rax), %xmm12   # gamma_R
    movsd 48(%rax), %xmm13   # e_R
    
    movsd %xmm7, -96(%rbp)
    movsd %xmm8, -104(%rbp)
    movsd %xmm9, -112(%rbp)
    movsd %xmm10, -120(%rbp)
    movsd %xmm11, -128(%rbp)
    movsd %xmm12, -136(%rbp)
    movsd %xmm13, -144(%rbp)
    
    movsd -8(%rbp), %xmm14
    minsd -40(%rbp), %xmm7
    minsd -72(%rbp), %xmm11
    minsd %xmm7, %xmm11
    ucomisd %xmm14, %xmm11
    jb .zero_flux
    
    movsd -80(%rbp), %xmm14
    mulsd -72(%rbp), %xmm14
    divsd -40(%rbp), %xmm14
    sqrtsd %xmm14, %xmm14
    
    movsd -136(%rbp), %xmm15
    mulsd -128(%rbp), %xmm15
    divsd -96(%rbp), %xmm15
    sqrtsd %xmm15, %xmm15
    
    movsd -48(%rbp), %xmm0
    subsd %xmm14, %xmm0
    movsd -104(%rbp), %xmm7
    minsd %xmm7, %xmm0
    
    movsd -48(%rbp), %xmm7
    addsd %xmm14, %xmm7
    movsd -104(%rbp), %xmm2
    addsd %xmm15, %xmm2
    maxsd %xmm2, %xmm7
    
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    ja .left_flux
    
    ucomisd %xmm2, %xmm7
    jb .right_flux
    
    jmp .left_flux
    
.left_flux:
    movsd -40(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    movsd -56(%rbp), %xmm2
    movsd -64(%rbp), %xmm3
    movsd -72(%rbp), %xmm4
    movsd -88(%rbp), %xmm6
    
    movsd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    
    movsd %xmm1, %xmm11
    mulsd %xmm1, %xmm11
    mulsd %xmm0, %xmm11
    addsd %xmm4, %xmm11
    mulsd %xmm1, %xmm11
    
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm2, %xmm12
    
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    mulsd %xmm3, %xmm13
    
    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm5
    movsd %xmm3, %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm5
    
    mulsd 0.5, %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    
    movq %rbx, %rax
    movq %r9, %rcx
    imulq $40, %rcx
    
    movsd %xmm10, (%rax,%rcx)
    movsd %xmm11, 8(%rax,%rcx)
    movsd %xmm12, 16(%rax,%rcx)
    movsd %xmm13, 24(%rax,%rcx)
    movsd %xmm5, 32(%rax,%rcx)
    
    jmp .next_face
    
.right_flux:
    movsd -96(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    movsd -112(%rbp), %xmm2
    movsd -120(%rbp), %xmm3
    movsd -128(%rbp), %xmm4
    movsd -144(%rbp), %xmm6
    
    movsd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    
    movsd %xmm1, %xmm11
    mulsd %xmm1, %xmm11
    mulsd %xmm0, %xmm11
    addsd %xmm4, %xmm11
    mulsd %xmm1, %xmm11
    
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm2, %xmm12
    
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    mulsd %xmm3, %xmm13
    
    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm5
    movsd %xmm3, %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm5
    
    mulsd 0.5, %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5
    
    movq %rbx, %rax
    movq %r9, %rcx
    imulq $40, %rcx
    
    movsd %xmm10, (%rax,%rcx)
    movsd %xmm11, 8(%rax,%rcx)
    movsd %xmm12, 16(%rax,%rcx)
    movsd %xmm13, 24(%rax,%rcx)
    movsd %xmm5, 32(%rax,%rcx)
    
    jmp .next_face
    
.zero_flux:
    movq %rbx, %rax
    movq %r9, %rcx
    imulq $40, %rcx
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rax,%rcx)
    movsd %xmm0, 8(%rax,%rcx)
    movsd %xmm0, 16(%rax,%rcx)
    movsd %xmm0, 24(%rax,%rcx)
    movsd %xmm0, 32(%rax,%rcx)
    
.next_face:
    incq %r9
    jmp .face_loop
    
.done:
    movq %r13, %rax
    addq $2, %rax
    shlq $3, %rax
    addq %rax, %rsp
    
    addq $1024, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
