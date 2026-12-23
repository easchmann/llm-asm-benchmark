.text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Parameters: rdi=n, rsi=q, rdx=shock, rcx=hybrid
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    # flux is at 16(%rbp)
    
    # Save parameters
    movq %rdi, %r12         # n
    movq %rsi, %r13         # q pointer
    movq %rdx, %r14         # shock pointer
    movq %rcx, %r15         # hybrid
    movq 16(%rbp), %rbx     # flux pointer
    
    # Allocate space for FP parameters and temporary arrays
    # FP params: 32 bytes
    # flatten: (n+2)*8 bytes
    # left_states: (n+2)*56 bytes
    # right_states: (n+2)*56 bytes
    subq $32, %rsp
    
    movsd %xmm0, 0(%rsp)    # tiny
    movsd %xmm1, 8(%rsp)    # smalldens
    movsd %xmm2, 16(%rsp)   # smallpres
    movsd %xmm3, 24(%rsp)   # cvisc
    
    # Allocate space for temporary arrays
    movq %r12, %rax
    addq $2, %rax           # n+2
    movq %rax, %r10         # r10 = n+2
    
    imulq $120, %rax        # (n+2)*120
    addq $15, %rax
    andq $-16, %rax         # Align to 16 bytes
    subq %rax, %rsp
    
    movq %rsp, %r11         # r11 = base of temp arrays
    
    # ===== STEP 1: FLATTENING =====
    # Initialize all coefficients to 1.0
    movq $-1, %rcx
.Lflat_loop:
    cmpq %r12, %rcx
    jg .Lflat_end
    
    movq %rcx, %rax
    addq $1, %rax           # c+1
    
    movsd .LC_one(%rip), %xmm0
    movsd %xmm0, (%r11, %rax, 8)
    
    incq %rcx
    jmp .Lflat_loop
    
.Lflat_end:
    
    # ===== STEP 2: RECONSTRUCTION =====
    movq $-1, %rcx
    
.Lrecon_loop:
    cmpq %r12, %rcx
    jg .Lrecon_end
    
    xorq %rdx, %rdx
    
.Lvar_loop:
    cmpq $7, %rdx
    jge .Lvar_end
    
    # Get q[7*(c+4)+v]
    movq %rcx, %rax
    addq $4, %rax
    imulq $7, %rax
    addq %rdx, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    # Calculate offset for left_states[c+1][v]
    movq %rcx, %rax
    addq $1, %rax           # c+1
    imulq $7, %rax
    addq %rdx, %rax         # 7*(c+1)+v (treating 56 bytes as 7 doubles of 8 bytes)
    
    # Add base offset (n+2)*8
    movq %r10, %r8
    imulq $8, %r8           # (n+2)*8
    addq %r8, %rax
    
    # Store in left_states
    movsd %xmm0, (%r11, %rax)
    
    # Calculate offset for right_states[c+1][v]
    movq %rcx, %rax
    addq $1, %rax           # c+1
    imulq $7, %rax
    addq %rdx, %rax         # 7*(c+1)+v
    
    # Add base offset (n+2)*64
    movq %r10, %r8
    imulq $64, %r8          # (n+2)*64
    addq %r8, %rax
    
    # Store in right_states
    movsd %xmm0, (%r11, %rax)
    
    incq %rdx
    jmp .Lvar_loop
    
.Lvar_end:
    incq %rcx
    jmp .Lrecon_loop
    
.Lrecon_end:
    
    # ===== STEP 3: RIEMANN SOLVER =====
    xorq %rcx, %rcx
    
.Lriemann_loop:
    cmpq %r12, %rcx
    jge .Lriemann_end
    
    # Initialize flux[f] to zero
    movq %rcx, %rax
    imulq $40, %rax         # f*40 (5 doubles * 8 bytes)
    
    movsd .LC_zero(%rip), %xmm0
    xorq %rdx, %rdx
    
.Lzero_loop:
    cmpq $5, %rdx
    jge .Lzero_end
    
    movsd %xmm0, (%rbx, %rax)
    addq $8, %rax
    incq %rdx
    jmp .Lzero_loop
    
.Lzero_end:
    incq %rcx
    jmp .Lriemann_loop
    
.Lriemann_end:
    
    # ===== STEP 4: VISCOSITY =====
    # (Placeholder for viscosity computations)
    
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
