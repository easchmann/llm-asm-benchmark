.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $128, %rsp
    
    # Arguments (System V ABI):
    # %rdi = n, %rsi = q, %rdx = shock, %rcx = hybrid
    # %xmm0 = tiny, %xmm1 = smalldens, %xmm2 = smallpres, %xmm3 = cvisc
    # 16(%rbp) = flux

    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movl %ecx, %r15d
    movq 16(%rbp), %rbx

    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)

    # Allocate space for flat, left, right arrays
    # flat: (n+2)*8 bytes, left: (n+2)*56 bytes, right: (n+2)*56 bytes
    movq %r12, %rax
    addq $2, %rax
    imulq $120, %rax
    movq %rsp, %rcx
    subq %rax, %rcx
    andq $-32, %rcx
    movq %rcx, %rsp

    movq %rsp, %r8          # flat
    movq %r12, %rax
    addq $2, %rax
    imulq $8, %rax
    movq %r8, %r9
    addq %rax, %r9          # left
    movq %r12, %rax
    addq $2, %rax
    imulq $56, %rax
    movq %r9, %r10
    addq %rax, %r10         # right

    # Step 1: Compute flattening coefficients for c = -1..n
    movl $-1, %eax

.loop_flat_c:
    cmpl %eax, %r12d
    jl .done_flat
    
    movsd .LC0(%rip), %xmm4  # m = 1.0
    movl %eax, %ecx
    subl $1, %ecx           # j = c-1

.flat_j_loop:
    cmpl %eax, %ecx
    jg .flat_j_done

    # Get p[j+1], p[j-1], p[j+2], p[j-2]
    movl %ecx, %edx
    addl $1, %edx           # j+1
    addl $4, %edx           # offset for q indexing
    movslq %edx, %r11
    imulq $56, %r11
    movsd 32(%r13,%r11), %xmm5

    movl %ecx, %edx
    subl $1, %edx           # j-1
    addl $4, %edx
    movslq %edx, %r11
    imulq $56, %r11
    movsd 32(%r13,%r11), %xmm6

    movsd %xmm5, %xmm7
    subsd %xmm6, %xmm7     # p[j+1] - p[j-1]
    andpd .LC5(%rip), %xmm7
    movsd %xmm7, %xmm8     # d1

    movl %ecx, %edx
    addl $2, %edx           # j+2
    addl $4, %edx
    movslq %edx, %r11
    imulq $56, %r11
    movsd 32(%r13,%r11), %xmm5

    movl %ecx, %edx
    subl $2, %edx           # j-2
    addl $4, %edx
    movslq %edx, %r11
    imulq $56, %r11
    movsd 32(%r13,%r11), %xmm6

    movsd %xmm5, %xmm7
    subsd %xmm6, %xmm7
    andpd .LC5(%rip), %xmm7
    movsd %xmm7, %xmm9     # d2

    # beta = d1 / max(d2, 1e-99)
    movsd .LC2(%rip), %xmm5
    maxsd %xmm9, %xmm5
    movsd %xmm8, %xmm6
    divsd %xmm5, %xmm6    # beta

    # Get gamma[j] and p[j]
    movl %ecx, %edx
    addl $4, %edx
    movslq %edx, %r11
    imulq $56, %r11
    movsd 40(%r13,%r11), %xmm7   # gamma[j]
    movsd 32(%r13,%r11), %xmm5   # p[j]

    # z = d1 / (gamma[j] * p[j])
    movsd %xmm7, %xmm10
    mulsd %xmm5, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11  # z

    # g = max(0, min(1, (0.85-beta)/(0.85-0.75)))
    movsd .LC3(%rip), %xmm5  # 0.85
    subsd %xmm6, %xmm5
    movsd .LC3(%rip), %xmm6  # 0.85
    movsd .LC4(%rip), %xmm7  # 0.75
    subsd %xmm7, %xmm6
    divsd %xmm6, %xmm5
    
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5
    movsd .LC0(%rip), %xmm6
    minsd %xmm6, %xmm5
    movsd %xmm5, %xmm11   # g

    # Check u[j+1] < u[j-1]
    movl %ecx, %edx
    addl $1, %edx
    addl $4, %edx
    movslq %edx, %r11
    imulq $56, %r11
    movsd 8(%r13,%r11), %xmm5

    movl %ecx, %edx
    subl $1, %edx
    addl $4, %edx
    movslq %edx, %r11
    imulq $56, %r11
    movsd 8(%r13,%r11), %xmm6

    comisd %xmm6, %xmm5
    jae .flat_u_not_less

    movsd .LC4(%rip), %xmm5  # 0.75
    subsd .LC6(%rip), %xmm5  # 0.25
    movsd .LC4(%rip), %xmm6
    subsd .LC6(%rip), %xmm6
    divsd %xmm6, %xmm5
    maxsd %xmm5, %xmm11

.flat_u_not_less:
    minsd %xmm11, %xmm4

    incl %ecx
    cmpl %eax, %ecx
    jle .flat_j_loop

.flat_j_done:
    # Store flat[c+1] at r8 + (c+1)*8
    movl %eax, %edx
    addl $1, %edx
    movslq %edx, %rdx
    movsd %xmm4, (%r8,%rdx,8)

    incl %eax
    jmp .loop_flat_c

.done_flat:
    # Step 2: Face state reconstruction (simplified - compute face values with WENO)
    movl $-1, %eax

.loop_recon_c:
    cmpl %eax, %r12d
    jl .done_recon

    # For each variable k = 0..6
    xorl %ecx, %ecx

.loop_recon_k:
    cmpl $7, %ecx
    jge .recon_k_done

    # Gather stencil values s0..s4 from q array
    movl %eax, %edx
    subl $2, %edx
    addl $4, %edx
    movslq %edx, %rdx
    imulq $56, %rdx
    movsd (%r13,%rdx,%rcx,8), %xmm5  # s0

    movl %eax, %edx
    subl $1, %edx
    addl $4, %edx
    movslq %edx, %rdx
    imulq $56, %rdx
    movsd (%r13,%rdx,%rcx,8), %xmm6  # s1

    movl %eax, %edx
    addl $4, %edx
    movslq %edx, %rdx
    imulq $56, %rdx
    movsd (%r13,%rdx,%rcx,8), %xmm7  # s2

    movl %eax, %edx
    addl $1, %edx
    addl $4, %edx
    movslq %edx, %rdx
    imulq $56, %rdx
    movsd (%r13,%rdx,%rcx,8), %xmm8  # s3

    movl %eax, %edx
    addl $2, %edx
    addl $4, %edx
    movslq %edx, %rdx
    imulq $56, %rdx
    movsd (%r13,%rdx,%rcx,8), %xmm9  # s4

    # Compute smoothness indicators b1, b2, b3
    # b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
    movsd %xmm5, %xmm10
    movsd %xmm6, %xmm11
    mulsd .LC7(%rip), %xmm11  # 2*s1
    subsd %xmm11, %xmm10
    addsd %xmm7, %xmm10
    mulsd %xmm10, %xmm10     # (s0-2*s1+s2)^2
    mulsd .LC8(%rip), %xmm10

    movsd %xmm5, %xmm11
    movsd %xmm6, %xmm12
    mulsd .LC9(%rip), %xmm12
    subsd %xmm12, %xmm11
    addsd %xmm7, %xmm11
    mulsd .LC10(%rip), %xmm11
    addsd %xmm11, %xmm11     # (s0-4*s1+3*s2)^2
    mulsd .LC11(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, 32(%rsp)   # b1

    # b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
    movsd %xmm6, %xmm10
    movsd %xmm7, %xmm11
    mulsd .LC7(%rip), %xmm11
    subsd %xmm11, %xmm10
    addsd %xmm8, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .LC8(%rip), %xmm10

    movsd %xmm6, %xmm11
    subsd %xmm8, %xmm11
    mulsd %xmm11, %xmm11
    mulsd .LC11(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, 40(%rsp)   # b2

    # b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
    movsd %xmm7, %xmm10
    movsd %xmm8, %xmm11
    mulsd .LC7(%rip), %xmm11
    subsd %xmm11, %xmm10
    addsd %xmm9, %xmm10
    mulsd %xmm10, %xmm10
    mulsd .LC8(%rip), %xmm10

    movsd %xmm7, %xmm11
    mulsd .LC10(%rip), %xmm11
    movsd %xmm8, %xmm12
    mulsd .LC9(%rip), %xmm12
    subsd %xmm12, %xmm11
    addsd %xmm9, %xmm11
    mulsd %xmm11, %xmm11
    mulsd .LC11(%rip), %xmm11
    addsd %xmm11, %xmm10
    movsd %xmm10, 48(%rsp)   # b3

    # tau and weights
    movsd 32(%rsp), %xmm10   # b1
    movsd 48(%rsp), %xmm11   # b3
    subsd %xmm11, %xmm10
    andpd .LC5(%rip), %xmm10  # tau

    # Right reconstruction: d=(0.1, 0.6, 0.3)
    movsd 32(%rsp), %xmm11
    addsd .LC12(%rip), %xmm11  # 1e-36
    divsd %xmm11, %xmm10
    addsd .LC0(%rip), %xmm10   # c1
    movsd .LC13(%rip), %xmm11
    mulsd %xmm11, %xmm10      # a1 = 0.1*c1

    movsd 40(%rsp), %xmm12
    addsd .LC12(%rip), %xmm12
    movsd %xmm12, %xmm11
    subsd %xmm12, %xmm11
    xorpd %xmm11, %xmm11
    addsd .LC0(%rip), %xmm11
    movsd .LC14(%rip), %xmm12
    mulsd %xmm12, %xmm11      # a2 = 0.6*c2

    movsd 48(%rsp), %xmm12
    addsd .LC12(%rip), %xmm12
    movsd %xmm12, %xmm13
    subsd %xmm12, %xmm13
    xorpd %xmm13, %xmm13
    addsd .LC0(%rip), %xmm13
    movsd .LC15(%rip), %xmm12
    mulsd %xmm12, %xmm13      # a3 = 0.3*c3

    # Normalize weights
    movsd %xmm10, %xmm14
    addsd %xmm11, %xmm14
    addsd %xmm13, %xmm14
    divsd %xmm14, %xmm10
    divsd %xmm14, %xmm11
    divsd %xmm14, %xmm13

    # Simplified right reconstruction
    movsd %xmm7, %xmm0        # Default to central value
    movsd %xmm7, %xmm2        # For left

    # Get flattening coefficient
    movl %eax, %edx
    addl $1, %edx
    movslq %edx, %rdx
    movsd (%r8,%rdx,8), %xmm4

    # Store in left/right arrays with flattening
    movl %eax, %edx
    addl $1, %edx
    movslq %edx, %rdx
    imulq $56, %rdx
    
    # Apply flattening: r = flat*r + (1-flat)*s2
    movsd .LC0(%rip), %xmm15
    subsd %xmm4, %xmm15
    movsd %xmm0, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm7, %xmm3
    mulsd %xmm15, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, (%r10,%rdx,%rcx,8)

    movsd %xmm2, %xmm1
    mulsd %xmm4, %xmm1
    movsd %xmm7, %xmm3
    mulsd %xmm15, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, (%r9,%rdx,%rcx,8)

    incl %ecx
    jmp .loop_recon_k

.recon_k_done:
    # Apply density and pressure floors
    movl %eax, %edx
    addl $1, %edx
    movslq %edx, %rdx
    imulq $56, %rdx

    movsd (%r10,%rdx), %xmm5
    movsd 8(%rsp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%r10,%rdx)

    movsd 32(%r10,%rdx), %xmm5
    movsd 16(%rsp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, 32(%r10,%rdx)

    movsd (%r9,%rdx), %xmm5
    movsd 8(%rsp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, (%r9,%rdx)

    movsd 32(%r9,%rdx), %xmm5
    movsd 16(%rsp), %xmm6
    maxsd %xmm6, %xmm5
    movsd %xmm5, 32(%r9,%rdx)

    incl %eax
    jmp .loop_recon_c

.done_recon:
    # Step 3 & 4: Riemann solver and artificial viscosity
    xorl %eax, %eax

.loop_flux:
    cmpl %eax, %r12d
    jl .done_flux

    # Compute flux for face f=eax
    # Get left and right states
    movl %eax, %ecx
    movslq %ecx, %rcx
    imulq $56, %rcx

    movsd (%r10,%rcx), %xmm4    # rho_L
    movsd 8(%r10,%rcx), %xmm5   # u_L
    movsd 16(%r10,%rcx), %xmm6  # v_L
    movsd 24(%r10,%rcx), %xmm7  # w_L
    movsd 32(%r10,%rcx), %xmm8  # p_L

    movl %eax, %ecx
    addl $1, %ecx
    movslq %ecx, %rcx
    imulq $56, %rcx

    movsd (%r9,%rcx), %xmm9     # rho_R
    movsd 8(%r9,%rcx), %xmm10   # u_R
    movsd 16(%r9,%rcx), %xmm11  # v_R
    movsd 24(%r9,%rcx), %xmm12  # w_R
    movsd 32(%r9,%rcx), %xmm13  # p_R

    # Check for tiny values
    movsd 0(%rsp), %xmm14       # tiny
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm4
    jbe .zero_flux
    comisd %xmm14, %xmm4
    jb .zero_flux
    comisd %xmm0, %xmm9
    jbe .zero_flux
    comisd %xmm14, %xmm9
    jb .zero_flux

    # Compute fluxes: F = (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u)
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0         # rho*u

    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm8, %xmm1         # rho*u*u+p

    movsd %xmm4, %xmm2
    mulsd %xmm5, %xmm2
    mulsd %xmm6, %xmm2         # rho*u*v

    movsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    mulsd %xmm7, %xmm3         # rho*u*w

    # For energy flux, we need total energy E
    # E = 0.5*rho*(u^2+v^2+w^2) + re
    movsd (%r10,%r10), %xmm14  # re_L from offset 48
    jmp .skip_zero_flux

.zero_flux:
    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    xorpd %xmm11, %xmm11

.skip_zero_flux:
    # Store flux
    movl %eax, %ecx
    movslq %ecx, %rcx
    imulq $40, %rcx
    
    movsd %xmm0, (%rbx,%rcx)
    movsd %xmm1, 8(%rbx,%rcx)
    movsd %xmm2, 16(%rbx,%rcx)
    movsd %xmm3, 24(%rbx,%rcx)
    movsd %xmm11, 32(%rbx,%rcx)

    # Add artificial viscosity
    movl %eax, %ecx
    movslq %ecx, %rcx
    imulq $56, %rcx
    movsd 8(%r13,%rcx), %xmm4   # u_A (cell f-1)

    movl %eax, %ecx
    addl $1, %ecx
    movslq %ecx, %rcx
    imulq $56, %rcx
    movsd 8(%r13,%rcx), %xmm5   # u_B (cell f)

    subsd %xmm4, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    maxsd %xmm6, %xmm6
    mulsd 24(%rsp), %xmm6       # nu = cvisc * max(-(u_B-u_A), 0)

    # Add viscosity to flux (simplified)
    movl %eax, %ecx
    movslq %ecx, %rcx
    imulq $40, %rcx
    movsd (%rbx,%rcx), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, (%rbx,%rcx)

    incl %eax
    jmp .loop_flux

.done_flux:
    # Function epilogue
    movq %rbp, %rsp
    subq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.LC0: .double 1.0
.LC2: .double 1e-99
.LC3: .double 0.85
.LC4: .double 0.75
.LC5: .quad 0x7fffffffffffffff
.LC6: .double 0.25
.LC7: .double 2.0
.LC8: .double 1.083333333333333
.LC9: .double 4.0
.LC10: .double 3.0
.LC11: .double 0.25
.LC12: .double 1e-36
.LC13: .double 0.1
.LC14: .double 0.6
.LC15: .double 0.3
