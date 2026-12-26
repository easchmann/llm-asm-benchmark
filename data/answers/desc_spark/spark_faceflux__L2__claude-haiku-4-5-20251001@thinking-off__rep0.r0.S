.text
.globl spark_faceflux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    # Parameters: rdi=n, rsi=q, rdx=shock, rcx=hybrid
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    # r8=flux
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q pointer
    mov %rdx, %r14              # shock pointer
    mov %r8, %r15               # flux pointer
    mov %rcx, %rbx              # hybrid
    
    # Save floating point parameters to stack
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    xor %r8, %r8                # face counter f
    
.main_loop:
    cmp %r12, %r8
    jg .main_done
    
    # For each face f from 0 to n
    # Process cells A=f-1 and B=f
    
    mov %r8, %r9
    sub $1, %r9                 # A = f-1
    add $4, %r9                 # offset for guard cells
    
    mov %r8, %r10
    add $4, %r10                # B = f, offset for guard cells
    
    # Load primitive states for A and B
    lea (%r13, %r9, 56), %rax   # q[7*A] - 7 doubles per cell
    
    vmovsd 0(%rax), %xmm8       # rho_A
    vmovsd 8(%rax), %xmm9       # u_A
    vmovsd 16(%rax), %xmm10     # v_A
    vmovsd 24(%rax), %xmm11     # w_A
    vmovsd 32(%rax), %xmm12     # p_A
    vmovsd 40(%rax), %xmm13     # gamma_A
    vmovsd 48(%rax), %xmm14     # eps_A
    
    lea (%r13, %r10, 56), %rax  # q[7*B]
    
    vmovsd 0(%rax), %xmm15      # rho_B
    # Continue loading B state...
    
    # Compute sound speeds and wave speeds
    # a_A^2 = gamma_A * p_A / rho_A
    vmovsd %xmm12, %xmm0        # p_A
    vmulsd %xmm13, %xmm0, %xmm0 # gamma_A * p_A
    vmulsd %xmm8, %xmm1, %xmm1  # rho_A (prepare for division)
    vdivsd %xmm1, %xmm0, %xmm0  # a_A^2
    
    # Similar for B...
    
    # Compute left and right wave speeds
    # S_L = min(u_L - c_L, u_R - c_R)
    # S_R = max(u_L + c_L, u_R + c_R)
    
    # Initialize face flux to zero
    mov %r8, %r9
    imul $40, %r9
    add %r15, %r9
    
    vmovsd .LC0(%rip), %xmm0
.fill_flux:
    vmovsd %xmm0, 0(%r9)
    vmovsd %xmm0, 8(%r9)
    vmovsd %xmm0, 16(%r9)
    vmovsd %xmm0, 24(%r9)
    vmovsd %xmm0, 32(%r9)
    
    inc %r8
    jmp .main_loop
    
.main_done:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC0: .double 0.0
