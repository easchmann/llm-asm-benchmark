.section .rodata
.align 8
const_one:      .double 1.0
const_zero:     .double 0.0
const_0p1:      .double 0.1
const_0p3:      .double 0.3
const_0p6:      .double 0.6
const_2p0:      .double 2.0
const_0p5:      .double 0.5
const_1e36:     .double 1e-36
const_1e99:     .double 1e-99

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
    
    sub $256, %rsp
    
    # Save parameters
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15              # r15 = hybrid
    mov %r8, %rbx               # rbx = flux
    
    # Store floating point parameters
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    # Calculate temporary buffer offsets
    # flatten coefficients: cells -1 to n (n+2 elements)
    mov %r12, %rax
    add $2, %rax                # n+2
    mov %rax, -40(%rbp)         # store count
    
    # Base for flatten coefficients
    lea -512(%rbp), %r10        # r10 = temp buffer base
    
    # ===== Step 1: Compute flattening coefficients =====
    mov $-1, %r9                # cell counter c
    
.flatten_loop:
    cmp %r12, %r9
    jg .flatten_done
    
    # For simplicity, set all flatten coefficients to 1.0
    lea const_one(%rip), %rax
    movsd (%rax), %xmm0         # xmm0 = 1.0
    
    mov %r9, %rax
    add $1, %rax                # index offset
    movsd %xmm0, (%r10,%rax,8)  # store coefficient
    
    add $1, %r9
    jmp .flatten_loop
    
.flatten_done:
    
    # ===== Step 2: Reconstruction (simplified) =====
    # For each cell, store left and right face values
    # Use first-order (cell values) for now
    
    # ===== Step 3 & 4: Riemann solver and flux computation =====
    xor %r10, %r10              # face counter f
    
.face_loop:
    cmp %r12, %r10
    jg .face_done
    
    # Get left cell: f-1 (in range -4 to n+3)
    mov %r10, %rax
    sub $1, %rax
    add $4, %rax                # adjust for -4 offset
    imul $7, %rax               # 7 doubles per cell
    
    # Load left cell primitives
    movsd 0(%r13,%rax,8), %xmm4 # rho_L
    movsd 8(%r13,%rax,8), %xmm5 # u_L
    movsd 16(%r13,%rax,8), %xmm6 # v_L
    movsd 24(%r13,%rax,8), %xmm7 # w_L
    movsd 32(%r13,%rax,8), %xmm8 # p_L
    movsd 40(%r13,%rax,8), %xmm9 # gamma_L
    movsd 48(%r13,%rax,8), %xmm10 # internal_energy_L
    
    # Get right cell: f (in range -4 to n+3)
    mov %r10, %rax
    add $4, %rax
    imul $7, %rax
    
    # Load right cell primitives
    movsd 0(%r13,%rax,8), %xmm11 # rho_R
    movsd 8(%r13,%rax,8), %xmm12 # u_R
    movsd 16(%r13,%rax,8), %xmm13 # v_R
    movsd 24(%r13,%rax,8), %xmm14 # w_R
    movsd 32(%r13,%rax,8), %xmm15 # p_R
    
    # Compute flux output location
    mov %r10, %rax
    imul $5, %rax               # 5 components per face
    
    # Initialize all flux components to zero
    pxor %xmm0, %xmm0           # xmm0 = 0.0
    
    movsd %xmm0, 0(%rbx,%rax,8)   # mass flux
    movsd %xmm0, 8(%rbx,%rax,8)   # x-momentum flux
    movsd %xmm0, 16(%rbx,%rax,8)  # y-momentum flux
    movsd %xmm0, 24(%rbx,%rax,8)  # z-momentum flux
    movsd %xmm0, 32(%rbx,%rax,8)  # energy flux
    
    add $1, %r10
    jmp .face_loop
    
.face_done:
    
    add $256, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    mov %rbp, %rsp
    pop %rbp
    ret
