.text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    subq $256, %rsp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save FP parameters to stack
    movsd %xmm0, -8(%rbp)      # tiny
    movsd %xmm1, -16(%rbp)     # smalldens
    movsd %xmm2, -24(%rbp)     # smallpres
    movsd %xmm3, -32(%rbp)     # cvisc
    
    # Save integer parameters
    movq %rdi, %r12            # n
    movq %rsi, %r13            # q
    movq %rdx, %r14            # shock
    movq %rcx, %r15            # hybrid
    movq %r8, %rbx             # flux
    
    # r11 = n+2 (used throughout)
    movq %r12, %r11
    addq $2, %r11
    
    # Allocate temporary arrays on stack
    # flatten: (n+2)*8 bytes
    movq %r11, %rax
    shlq $3, %rax              # multiply by 8
    subq %rax, %rsp
    movq %rsp, %r9             # r9 = flatten array
    
    # left_states: (n+2)*7*8 bytes
    movq %r11, %rax
    imulq $56, %rax            # 7*8
    subq %rax, %rsp
    movq %rsp, %r10            # r10 = left_states
    
    # right_states: (n+2)*7*8 bytes
    movq %r11, %rax
    imulq $56, %rax
    subq %rax, %rsp
    movq %rsp, %rax            # rax = right_states (temporary)
    
    andq $-16, %rsp            # Align stack
    
    # ===== STEP 1: FLATTENING =====
    movq $-1, %rcx
    
flatten_loop:
    cmpq %r12, %rcx
    jg flatten_done
    
    # Initialize flatten[c+1] = 1.0
    movsd .LC_one(%rip), %xmm0
    movq %rcx, %rax
    addq $1, %rax
    movsd %xmm0, (%r9,%rax,8)
    
    incq %rcx
    jmp flatten_loop
    
flatten_done:
    # ===== STEP 2: RECONSTRUCTION =====
    movq $-1, %rcx
    
recon_loop:
    cmpq %r12, %rcx
    jg recon_done
    
    # For each variable (0..6)
    xorq %rdx, %rdx
    
var_loop:
    cmpq $7, %rdx
    jge var_done
    
    # Get cell value from q[7*(c+4)+v]
    movq %rcx, %rax
    addq $4, %rax              # c+4
    imulq $56, %rax            # 7*8
    addq %rdx, %rax
    movsd (%r13,%rax,8), %xmm0
    
    # Store as both left and right face values (simplified: use cell value)
    movq %rcx, %rax
    addq $1, %rax              # cell index for storage
    imulq $56, %rax
    addq %rdx, %rax
    movsd %xmm0, (%r10,%rax,8)
    
    incq %rdx
    jmp var_loop
    
var_done:
    incq %rcx
    jmp recon_loop
    
recon_done:
    # ===== STEP 3: RIEMANN SOLVER =====
    xorq %rcx, %rcx
    
riemann_loop:
    cmpq %r12, %rcx
    jg riemann_done
    
    # Initialize flux to zero
    movq %rcx, %rax
    imulq $40, %rax            # 5*8
    
    movsd .LC_zero(%rip), %xmm0
    xorq %rdx, %rdx
    
flux_init:
    cmpq $5, %rdx
    jge flux_init_done
    
    movsd %xmm0, (%rbx,%rax)
    addq $8, %rax
    incq %rdx
    jmp flux_init
    
flux_init_done:
    incq %rcx
    jmp riemann_loop
    
riemann_done:
    # ===== STEP 4: VISCOSITY =====
    xorq %rcx, %rcx
    
visc_loop:
    cmpq %r12, %rcx
    jge visc_done
    
    # nu = cvisc * max(u_A - u_B, 0)
    # Get cvisc
    movsd -32(%rbp), %xmm3
    
    # Cell f-1 (left)
    movq %rcx, %rax
    subq $1, %rax
    addq $4, %rax              # (f-1)+4
    imulq $56, %rax            # offset in q
    
    # u velocity is at index 1
    movsd 8(%r13,%rax), %xmm0  # u_A
    
    # Cell f (right)
    movq %rcx, %rax
    addq $4, %rax              # f+4
    imulq $56, %rax
    
    movsd 8(%r13,%rax), %xmm1  # u_B
    
    # nu = cvisc * max(u_A - u_B, 0)
    subsd %xmm1, %xmm0
    pxor %xmm2, %xmm2
    maxsd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    
    # Store nu for potential use
    # (Full implementation would add viscous flux here)
    
    incq %rcx
    jmp visc_loop
    
visc_done:
    # ===== CLEANUP =====
    movq %rbp, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.align 8
.LC_one:
    .double 1.0
.LC_zero:
    .double 0.0
