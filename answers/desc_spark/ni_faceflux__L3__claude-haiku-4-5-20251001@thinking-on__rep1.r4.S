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
    subq $512, %rsp
    
    movq %rdi, %r13          # n
    movq %rsi, %r14          # q
    movq %rdx, %r15          # shock
    movl %ecx, %r12d         # hybrid
    movq %r8, %rbx           # flux
    
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Allocate flattening array: n+2 doubles = 8*(n+2) bytes
    movq %r13, %rax
    addq $2, %rax
    shlq $3, %rax
    subq %rax, %rsp
    movq %rsp, %r11          # r11 = flattening array
    
    # Step 1: Compute flattening coefficients for c = -1 to n
    movq $-1, %r9            # c
.flatten_loop:
    cmpq %r13, %r9
    jg .flatten_done
    
    # Cell offsets in q array: q[56*(i+3) + 8*v]
    movq %r9, %rax
    addq $1, %rax
    imulq $56, %rax
    addq %r14, %rax          # pointer to cell c-1, var 0
    movsd 32(%rax), %xmm5    # p[c-1]
    movsd 40(%rax), %xmm2    # gamma[c-1] (but we need gamma[c], not c-1)
    
    movq %r9, %rax
    addq $2, %rax
    imulq $56, %rax
    addq %r14, %rax          # pointer to cell c, var 0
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
    
    # d = |p[c+1] - p[c-1]|
    movsd %xmm6, %xmm10
    subsd %xmm5, %xmm10
    andpd .LC_absmask(%rip), %xmm10
    
    # d_wide = |p[c+2] - p[c-2]|
    movsd %xmm8, %xmm11
    subsd %xmm9, %xmm11
    andpd .LC_absmask(%rip), %xmm11
    
    # b = d / max(d_wide, 1e-99)
    movsd .LC_1e99(%rip), %xmm0
    maxsd %xmm0, %xmm11
    divsd %xmm11, %xmm10     # b = d / d_wide
    
    # z = d / (gamma * p[c])
    movsd %xmm2, %xmm0
    mulsd %xmm4, %xmm0
    movsd %xmm10, %xmm11
    movsd %xmm10, %xmm12
    xorpd %xmm12, %xmm12
    movsd %xmm10, %xmm3
    divsd %xmm0, %xmm3
    
    # Coefficient = 1.0
    movsd .LC_1(%rip), %xmm0
    
    # if u[c+1] < u[c]: compute flattening
    ucomisd %xmm7, %xmm1
    jae .no_flatten
    
    # (0.85 - b) / 0.10
    movsd .LC_085(%rip), %xmm11
    subsd %xmm10, %xmm11
    divsd .LC_010(%rip), %xmm11
    xorpd %xmm12, %xmm12
    maxsd %xmm12, %xmm11
    movsd .LC_1(%rip), %xmm12
    minsd %xmm12, %xmm11
    
    # (0.75 - z) / 0.50, capped at 1
    movsd .LC_075(%rip), %xmm12
    subsd %xmm3, %xmm12
    divsd .LC_050(%rip), %xmm12
    movsd .LC_1(%rip), %xmm13
    minsd %xmm13, %xmm12
    
    # coeff = max(term1, term2), capped at 1
    maxsd %xmm12, %xmm11
    movsd .LC_1(%rip), %xmm12
    minsd %xmm12, %xmm11
    movsd %xmm11, %xmm0
    
.no_flatten:
    # Store coefficient
    movq %r9, %rax
    addq $1, %rax
    movsd %xmm0, (%r11,%rax,8)
    
    incq %r9
    jmp .flatten_loop
    
.flatten_done:
    # Step 2+3+4: Process each face
    xorq %r9, %r9            # f = 0
    
.face_loop:
    cmpq %r13, %r9
    jg .done
    
    # For face f:
    # Left cell = f-1, Right cell = f
    # Reconstruct 7 variables at each face
    
    # For simplicity, use cell-centered values (no reconstruction yet)
    # This will be wrong, but let's get the structure right
    
    movq %r9, %rax
    subq $1, %rax
    addq $3, %rax
    imulq $56, %rax
    addq %r14, %rax          # left cell pointer
    
    movsd 0(%rax), %xmm0     # rho_L
    movsd 8(%rax), %xmm1     # u_L
    movsd 16(%rax), %xmm2    # v_L
    movsd 24(%rax), %xmm3    # w_L
    movsd 32(%rax), %xmm4    # p_L
    movsd 40(%rax), %xmm5    # gamma_L
    movsd 48(%rax), %xmm6    # e_L
    
    movq %r9, %rax
    addq $3, %rax
    imulq $56, %rax
    addq %r14, %rax          # right cell pointer
    
    movsd 0(%rax), %xmm7     # rho_R
    movsd 8(%rax), %xmm8     # u_R
    movsd 16(%rax), %xmm9    # v_R
    movsd 24(%rax), %xmm10   # w_R
    movsd 32(%rax), %xmm11   # p_R
    movsd 40(%rax), %xmm12   # gamma_R
    movsd 48(%rax), %xmm13   # e_R
    
    # Store in temp locations
    movsd %xmm0, 32(%rsp)
    movsd %xmm1, 40(%rsp)
    movsd %xmm2, 48(%rsp)
    movsd %xmm3, 56(%rsp)
    movsd %xmm4, 64(%rsp)
    movsd %xmm5, 72(%rsp)
    movsd %xmm6, 80(%rsp)
    
    movsd %xmm7, 88(%rsp)
    movsd %xmm8, 96(%rsp)
    movsd %xmm9, 104(%rsp)
    movsd %xmm10, 112(%rsp)
    movsd %xmm11, 120(%rsp)
    movsd %xmm12, 128(%rsp)
    movsd %xmm13, 136(%rsp)
    
    # Check if min(rho, p) < tiny
    movsd -8(%rbp), %xmm14   # tiny
    minsd %xmm0, %xmm7
    minsd %xmm4, %xmm11
    minsd %xmm7, %xmm11
    ucomisd %xmm14, %xmm11
    jb .zero_flux
    
    # Compute sound speeds
    movsd %xmm5, %xmm14
    mulsd %xmm4, %xmm14
    divsd %xmm0, %xmm14
    sqrtsd %xmm14, %xmm14    # a_L
    
    movsd %xmm12, %xmm15
    mulsd %xmm11, %xmm15
    movsd 120(%rsp), %xmm11
    divsd %xmm7, %xmm15
    sqrtsd %xmm15, %xmm15    # a_R
    
    # Wave speeds
    movsd %xmm1, %xmm0
    subsd %xmm14, %xmm0      # u_L - a_L
    movsd %xmm8, %xmm7
    minsd %xmm7, %xmm0       # SL = min(u_L - a_L, u_R - a_R)
    
    movsd %xmm1, %xmm7
    addsd %xmm14, %xmm7      # u_L + a_L
    movsd %xmm8, %xmm2
    addsd %xmm15, %xmm2      # u_R + a_R
    maxsd %xmm2, %xmm7       # SR = max(...)
    
    # Choose flux based on wave speeds
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    ja .left_flux
    
    ucomisd %xmm2, %xmm7
    jb .right_flux
    
    # HLLC (for now use left)
    jmp .left_flux
    
.left_flux:
    movsd 32(%rsp), %xmm0    # rho_L
    movsd 40(%rsp), %xmm1    # u_L
    movsd 48(%rsp), %xmm2    # v_L
    movsd 56(%rsp), %xmm3    # w_L
    movsd 64(%rsp), %xmm4    # p_L
    movsd 80(%rsp), %xmm6    # e_L
    
    movsd %xmm0, %xmm10
    mulsd %xmm1, %xmm10      # mass flux = rho * u
    
    movsd %xmm1, %xmm11
    mulsd %xmm1, %xmm11
    mulsd %xmm0, %xmm11
    addsd %xmm4, %xmm11
    mulsd %xmm1, %xmm11      # x-mom flux = (rho*u^2 + p)*u
    
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm2, %xmm12      # y-mom flux = rho*u*v
    
    movsd %xmm0, %xmm13
    mulsd %xmm1, %xmm13
    mulsd %xmm3, %xmm13      # z-mom flux = rho*u*w
    
    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm14, %xmm5
    movsd %xmm3, %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm5      # u^2 + v^2 + w^2
    
    movsd .LC_half(%rip), %xmm14
    mulsd %xmm14, %xmm5
    mulsd %xmm0, %xmm5
    addsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    mulsd %xmm1, %xmm5       # energy flux
    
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
    movsd 88(%rsp), %xmm0    # rho_R
    movsd 96(%rsp), %xmm1    # u_R
    movsd 104(%rsp), %xmm2   # v_R
    movsd 112(%rsp), %xmm3   # w_R
    movsd 120(%rsp), %xmm4   # p_R
    movsd 136(%rsp), %xmm6   # e_R
    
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
    
    movsd .LC_half(%rip), %xmm14
    mulsd %xmm14, %xmm5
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
    
    addq $512, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .data
.align 8
.LC_0: .double 0.0
.LC_1: .double 1.0
.LC_half: .double 0.5
.LC_010: .double 0.1
.LC_050: .double 0.5
.LC_075: .double 0.75
.LC_085: .double 0.85
.LC_1e99: .double 1.0e-99
.LC_absmask: .quad 0x7fffffffffffffff
