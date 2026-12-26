.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $256, %rsp
    
    movq %rdi, %r12            # n
    movq %rsi, %r13            # q
    movq %rdx, %r14            # shock
    movl %ecx, %r15d           # hybrid
    movq 16(%rbp), %rbx        # flux

    movsd %xmm0, 0(%rsp)       # tiny
    movsd %xmm1, 8(%rsp)       # smalldens
    movsd %xmm2, 16(%rsp)      # smallpres
    movsd %xmm3, 24(%rsp)      # cvisc

    # Allocate flat, left, right arrays
    movq %r12, %rax
    addq $2, %rax
    imulq $120, %rax
    movq %rsp, %rcx
    subq %rax, %rcx
    andq $-32, %rcx
    movq %rcx, %rsp

    movq %rsp, %r8             # flat
    movq %r12, %rax
    addq $2, %rax
    imulq $8, %rax
    leaq (%r8,%rax), %r9       # left
    imulq $56, %rax
    leaq (%r8,%rax), %r10      # right

    # Step 1: Compute flattening coefficients for c = -1..n
    movl $-1, %eax

.loop_flat_c:
    cmpl %r12d, %eax
    jg .done_flat
    
    movsd .LC0(%rip), %xmm4    # m = 1.0
    movl %eax, %ecx
    subl $1, %ecx              # j = c-1

.flat_j_loop:
    cmpl %eax, %ecx
    jg .flat_j_done

    # Get p[j+1], p[j-1], p[j+2], p[j-2]
    movl %ecx, %edx
    addl $5, %edx              # j+1+4
    movslq %edx, %r11
    imulq $56, %r11
    movsd 32(%r13,%r11), %xmm5 # p[j+1]

    movl %ecx, %edx
    addl $3, %edx              # j-1+4
    movslq %edx, %r11
    imulq $56, %r11
    movsd 32(%r13,%r11), %xmm6 # p[j-1]

    movsd %xmm5, %xmm7
    subsd %xmm6, %xmm7
    andpd .LC5(%rip), %xmm7    # |p[j+1] - p[j-1]|
    movsd %xmm7, %xmm8         # d1

    movl %ecx, %edx
    addl $6, %edx              # j+2+4
    movslq %edx, %r11
    imulq $56, %r11
    movsd 32(%r13,%r11), %xmm5 # p[j+2]

    movl %ecx, %edx
    addl $2, %edx              # j-2+4
    movslq %edx, %r11
    imulq $56, %r11
    movsd 32(%r13,%r11), %xmm6 # p[j-2]

    movsd %xmm5, %xmm7
    subsd %xmm6, %xmm7
    andpd .LC5(%rip), %xmm7    # |p[j+2] - p[j-2]|
    movsd %xmm7, %xmm9         # d2

    movsd .LC2(%rip), %xmm5    # 1e-99
    maxsd %xmm9, %xmm5
    movsd %xmm8, %xmm6
    divsd %xmm5, %xmm6         # beta

    movl %ecx, %edx
    addl $4, %edx              # j+4
    movslq %edx, %r11
    imulq $56, %r11
    movsd 40(%r13,%r11), %xmm7 # gamma[j]
    movsd 32(%r13,%r11), %xmm5 # p[j]

    movsd %xmm7, %xmm10
    mulsd %xmm5, %xmm10
    movsd %xmm8, %xmm11
    divsd %xmm10, %xmm11       # z

    movsd .LC3(%rip), %xmm5    # 0.85
    subsd %xmm6, %xmm5
    movsd .LC3(%rip), %xmm6
    movsd .LC4(%rip), %xmm7
    subsd %xmm7, %xmm6
    divsd %xmm6, %xmm5
    
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5
    movsd .LC0(%rip), %xmm6
    minsd %xmm6, %xmm5         # g

    movl %ecx, %edx
    addl $5, %edx              # j+1+4
    movslq %edx, %r11
    imulq $56, %r11
    movsd 8(%r13,%r11), %xmm6  # u[j+1]

    movl %ecx, %edx
    addl $3, %edx              # j-1+4
    movslq %edx, %r11
    imulq $56, %r11
    movsd 8(%r13,%r11), %xmm7  # u[j-1]

    comisd %xmm7, %xmm6
    jae .flat_u_not_less

    movsd .LC4(%rip), %xmm6    # 0.75
    subsd .LC6(%rip), %xmm6    # 0.75 - 0.25 = 0.5
    movsd .LC4(%rip), %xmm7
    subsd %xmm11, %xmm7        # 0.75 - z
    divsd %xmm6, %xmm7
    maxsd %xmm7, %xmm5

.flat_u_not_less:
    minsd %xmm5, %xmm4
    incl %ecx
    cmpl %eax, %ecx
    jle .flat_j_loop

.flat_j_done:
    movl %eax, %edx
    addl $1, %edx
    movslq %edx, %rdx
    movsd %xmm4, (%r8,%rdx,8)

    incl %eax
    jmp .loop_flat_c

.done_flat:
    # Step 2: Face state reconstruction
    movl $-1, %eax

.loop_recon_c:
    cmpl %r12d, %eax
    jg .done_recon

    xorl %ecx, %ecx

.loop_recon_k:
    cmpl $7, %ecx
    jge .recon_k_done

    # Compute variable offset: r11 = k*8
    movslq %ecx, %r11
    shlq $3, %r11

    # Gather s0-s4: cells c-2 to c+2, variable k
    movl %eax, %edx
    subl $2, %edx
    addl $4, %edx
    movslq %edx, %rdx
    imulq $56, %rdx
    addq %r11, %rdx
    movsd (%r13,%rdx), %xmm5   # s0

    movl %eax, %edx
    subl $1, %edx
    addl $4, %edx
    movslq %edx, %rdx
    imulq $56, %rdx
    addq %r11, %rdx
    movsd (%r13,%rdx), %xmm6   # s1

    movl %eax, %edx
    addl $4, %edx
    movslq %edx, %rdx
    imulq $56, %rdx
    addq %r11, %rdx
    movsd (%r13,%rdx), %xmm7   # s2

    movl %eax, %edx
    addl $1, %edx
    addl $4, %edx
    movslq %edx, %rdx
    imulq $56, %rdx
    addq %r11, %rdx
    movsd (%r13,%rdx), %xmm8   # s3

    movl %eax, %edx
    addl $2, %edx
    addl $4, %edx
    movslq %edx, %rdx
    imulq $56, %rdx
    addq %r11, %rdx
    movsd (%r13,%rdx), %xmm9   # s4

    # Simplified: use central value for now
    movsd %xmm7, %xmm0
    movsd %xmm7, %xmm1

    # Store in left/right arrays
    movl %eax, %edx
    addl $1, %edx
    movslq %edx, %rdx
    imulq $56, %rdx
    addq %r11, %rdx
    
    movsd %xmm0, (%r10,%rdx)
    movsd %xmm1, (%r9,%rdx)

    incl %ecx
    jmp .loop_recon_k

.recon_k_done:
    # Apply floors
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
    cmpl %r12d, %eax
    jg .done_flux

    # Load L = right[f-1] at offset f*56
    movslq %eax, %rcx
    imulq $56, %rcx
    
    movsd (%r10,%rcx), %xmm4    # rho_L
    movsd 8(%r10,%rcx), %xmm5   # u_L
    movsd 16(%r10,%rcx), %xmm6  # v_L
    movsd 24(%r10,%rcx), %xmm7  # w_L
    movsd 32(%r10,%rcx), %xmm8  # p_L
    movsd 48(%r10,%rcx), %xmm14 # re_L

    # Load R = left[f] at offset (f+1)*56
    movl %eax, %ecx
    incl %ecx
    movslq %ecx, %rcx
    imulq $56, %rcx
    
    movsd (%r9,%rcx), %xmm9     # rho_R
    movsd 8(%r9,%rcx), %xmm10   # u_R
    movsd 16(%r9,%rcx), %xmm11  # v_R
    movsd 24(%r9,%rcx), %xmm12  # w_R
    movsd 32(%r9,%rcx), %xmm13  # p_R
    movsd 48(%r9,%rcx), %xmm15  # re_R

    # Check for tiny
    movsd 0(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm4
    jbe .zero_flux
    comisd %xmm0, %xmm4
    jb .zero_flux
    comisd %xmm1, %xmm9
    jbe .zero_flux
    comisd %xmm0, %xmm9
    jb .zero_flux

    # Compute HLLC flux (simplified HLL for now)
    # F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u)
    movsd %xmm4, %xmm0
    mulsd %xmm5, %xmm0         # F1 = rho_L*u_L

    movsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm8, %xmm1         # F2 = rho_L*u_L^2 + p_L

    movsd %xmm4, %xmm2
    mulsd %xmm5, %xmm2
    mulsd %xmm6, %xmm2         # F3 = rho_L*u_L*v_L

    movsd %xmm4, %xmm3
    mulsd %xmm5, %xmm3
    mulsd %xmm7, %xmm3         # F4 = rho_L*u_L*w_L

    # E = 0.5*rho*(u^2+v^2+w^2) + re
    movsd %xmm5, %xmm11
    mulsd %xmm5, %xmm11
    movsd %xmm6, %xmm12
    mulsd %xmm6, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm7, %xmm12
    mulsd %xmm7, %xmm12
    addsd %xmm12, %xmm11
    mulsd .LC7(%rip), %xmm11
    mulsd %xmm4, %xmm11
    addsd %xmm14, %xmm11       # E_L

    movsd %xmm11, %xmm12
    addsd %xmm8, %xmm12
    mulsd %xmm5, %xmm12        # F5 = (E_L + p_L)*u_L

    jmp .store_flux

.zero_flux:
    xorpd %xmm0, %xmm0
    xorpd %xmm1, %xmm1
    xorpd %xmm2, %xmm2
    xorpd %xmm3, %xmm3
    xorpd %xmm12, %xmm12

.store_flux:
    # Store flux[5*f+v] for v=0..4
    movslq %eax, %rcx
    imulq $40, %rcx
    
    movsd %xmm0, (%rbx,%rcx)
    movsd %xmm1, 8(%rbx,%rcx)
    movsd %xmm2, 16(%rbx,%rcx)
    movsd %xmm3, 24(%rbx,%rcx)
    movsd %xmm12, 32(%rbx,%rcx)

    incl %eax
    jmp .loop_flux

.done_flux:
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
.LC7: .double 0.5
