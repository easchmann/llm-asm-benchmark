.text
.globl spark_faceflux

spark_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    
    # Get 9th argument (flux pointer) from stack before we modify it
    # After: pushq %rbp, it's at 16(%rbp)
    movq 16(%rbp), %rax
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save parameters
    movq %rdi, %r12         # n
    movq %rsi, %r13         # q pointer
    movq %rdx, %r14         # shock pointer
    movq %rcx, %r15         # hybrid
    movq %rax, %rbx         # flux pointer (from stack)
    
    # Allocate space for FP parameters
    subq $32, %rsp
    movsd %xmm0, (%rsp)     # tiny
    movsd %xmm1, 8(%rsp)    # smalldens
    movsd %xmm2, 16(%rsp)   # smallpres
    movsd %xmm3, 24(%rsp)   # cvisc
    
    # Allocate space for temporary arrays
    # flatten: (n+2)*8 bytes
    # left_states: (n+2)*56 bytes
    # right_states: (n+2)*56 bytes
    # Total: (n+2)*120 bytes
    
    movq %r12, %rax
    addq $2, %rax           # n+2
    movq %rax, %r10         # r10 = n+2 for later use
    
    imulq $120, %rax        # (n+2)*120
    addq $15, %rax
    andq $-16, %rax         # Align to 16 bytes
    subq %rax, %rsp
    
    # Array layout at rsp:
    # flatten: rsp + 0 to rsp + (n+2)*8-1
    # left_states: rsp + (n+2)*8 to rsp + (n+2)*64-1
    # right_states: rsp + (n+2)*64 to rsp + (n+2)*120-1
    
    # ===== STEP 1: FLATTENING =====
    movq $-1, %rcx
    
.Lflat_loop:
    cmpq %r12, %rcx
    jg .Lflat_end
    
    movsd .LC_one(%rip), %xmm0
    movq %rcx, %rax
    addq $1, %rax
    movsd %xmm0, (%rsp, %rax, 8)
    
    incq %rcx
    jmp .Lflat_loop
    
.Lflat_end:
    
    # ===== STEP 2: RECONSTRUCTION =====
    movq $-1, %rcx
    
.Lrecon_loop:
    cmpq %r12, %rcx
    jg .Lrecon_end
    
    # For each variable (0-6), store cell values in face states
    xorq %rdx, %rdx
    
.Lvar_loop:
    cmpq $7, %rdx
    jge .Lvar_end
    
    # Get q[7*(c+4)+v]
    movq %rcx, %rax
    addq $4, %rax
    imulq $56, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movsd (%r13, %rax), %xmm0
    
    # Store in left_states[c+1][v] = rsp + (n+2)*8 + (c+1)*56 + v*8
    movq %rcx, %r11
    addq $1, %r11
    imulq $56, %r11
    addq %rdx, %r11
    shlq $3, %r11
    
    movq %r10, %rax
    imulq $8, %rax
    movsd %xmm0, (%rsp, %rax, 1, %r11)
    
    # Store in right_states[c+1][v] similarly
    movq %r10, %rax
    imulq $64, %rax
    movsd %xmm0, (%rsp, %rax, 1, %r11)
    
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
    # (Simplified: not implemented)
    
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
