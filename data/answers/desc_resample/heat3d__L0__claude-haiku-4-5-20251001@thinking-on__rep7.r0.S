.section .rodata
.align 8
const_0_125: .double 0.125
const_0_25:  .double 0.25

.text
.globl heat3d
.align 16
heat3d:
    # Arguments: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    
    testq %rdi, %rdi
    jz .Lend
    
    cmpq $3, %rsi
    jl .Lend
    
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Precompute constants
    movq %rsi, %r12            # r12 = n
    movq %rsi, %r13
    salq $3, %r13              # r13 = n * 8
    movq %rsi, %r14
    imulq %rsi, %r14
    salq $3, %r14              # r14 = n * n * 8
    
    # Load float constants into XMM registers
    movsd const_0_125(%rip), %xmm12
    movsd const_0_25(%rip), %xmm11
    
    xorq %r15, %r15            # r15 = t = 0
    
.Ltstep_loop:
    cmpq %rdi, %r15
    jge .Ltsteps_done
    
    # Phase 1: compute B from A
    movq $1, %r8               # i = 1
.Li_phase1:
    movq %r12, %rax
    subq $1, %rax              # rax = n - 1
    cmpq %rax, %r8
    jge .Li_phase1_end
    
    movq $1, %r9               # j = 1
.Lj_phase1:
    cmpq %rax, %r9
    jge .Lj_phase1_end
    
    movq $1, %r10              # k = 1
.Lk_phase1:
    cmpq %rax, %r10
    jge .Lk_phase1_end
    
    # Compute base index: (i*n + j)*n + k
    movq %r8, %r11
    imulq %r12, %r11
    addq %r9, %r11
    imulq %r12, %r11
    addq %r10, %r11
    
    # Convert to byte offset
    movq %r11, %rbx
    salq $3, %rbx
    
    # Load 7 values
    movsd (%rdx,%rbx,1), %xmm0           # A[i,j,k]
    
    movq %rbx, %rax
    addq %r14, %rax
    movsd (%rdx,%rax,1), %xmm1           # A[i+1,j,k]
    
    movq %rbx, %rax
    subq %r14, %rax
    movsd (%rdx,%rax,1), %xmm2           # A[i-1,j,k]
    
    movq %rbx, %rax
    addq %r13, %rax
    movsd (%rdx,%rax,1), %xmm3           # A[i,j+1,k]
    
    movq %rbx, %rax
    subq %r13, %rax
    movsd (%rdx,%rax,1), %xmm4           # A[i,j-1,k]
    
    movq %rbx, %rax
    addq $8, %rax
    movsd (%rdx,%rax,1), %xmm5           # A[i,j,k+1]
    
    movq %rbx, %rax
    subq $8, %rax
    movsd (%rdx,%rax,1), %xmm6           # A[i,j,k-1]
    
    # Compute: 0.125 * (sum of neighbors) + 0.25 * center
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1        # xmm1 = sum of all 6 neighbors
    
    mulsd %xmm12, %xmm1       # multiply by 0.125
    
    mulsd %xmm11, %xmm0       # center * 0.25
    
    addsd %xmm0, %xmm1        # result
    
    # Store in B
    movsd %xmm1, (%rcx,%rbx,1)
    
    incq %r10
    jmp .Lk_phase1
    
.Lk_phase1_end:
    incq %r9
    jmp .Lj_phase1
    
.Lj_phase1_end:
    incq %r8
    jmp .Li_phase1
    
.Li_phase1_end:
    
    # Phase 2: compute A from B
    movq $1, %r8               # i = 1
.Li_phase2:
    movq %r12, %rax
    subq $1, %rax
    cmpq %rax, %r8
    jge .Li_phase2_end
    
    movq $1, %r9               # j = 1
.Lj_phase2:
    cmpq %rax, %r9
    jge .Lj_phase2_end
    
    movq $1, %r10              # k = 1
.Lk_phase2:
    cmpq %rax, %r10
    jge .Lk_phase2_end
    
    # Compute base index
    movq %r8, %r11
    imulq %r12, %r11
    addq %r9, %r11
    imulq %r12, %r11
    addq %r10, %r11
    
    # Convert to byte offset
    movq %r11, %rbx
    salq $3, %rbx
    
    # Load 7 values from B
    movsd (%rcx,%rbx,1), %xmm0           # B[i,j,k]
    
    movq %rbx, %rax
    addq %r14, %rax
    movsd (%rcx,%rax,1), %xmm1           # B[i+1,j,k]
    
    movq %rbx, %rax
    subq %r14, %rax
    movsd (%rcx,%rax,1), %xmm2           # B[i-1,j,k]
    
    movq %rbx, %rax
    addq %r13, %rax
    movsd (%rcx,%rax,1), %xmm3           # B[i,j+1,k]
    
    movq %rbx, %rax
    subq %r13, %rax
    movsd (%rcx,%rax,1), %xmm4           # B[i,j-1,k]
    
    movq %rbx, %rax
    addq $8, %rax
    movsd (%rcx,%rax,1), %xmm5           # B[i,j,k+1]
    
    movq %rbx, %rax
    subq $8, %rax
    movsd (%rcx,%rax,1), %xmm6           # B[i,j,k-1]
    
    # Compute result
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    
    mulsd %xmm12, %xmm1
    
    mulsd %xmm11, %xmm0
    
    addsd %xmm0, %xmm1
    
    # Store in A
    movsd %xmm1, (%rdx,%rbx,1)
    
    incq %r10
    jmp .Lk_phase2
    
.Lk_phase2_end:
    incq %r9
    jmp .Lj_phase2
    
.Lj_phase2_end:
    incq %r8
    jmp .Li_phase2
    
.Li_phase2_end:
    
    incq %r15
    jmp .Ltstep_loop
    
.Ltsteps_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
.Lend:
    retq
