.globl heat3d
heat3d:
    # Arguments:
    # %rdi = tsteps
    # %rsi = n  
    # %rdx = A
    # %rcx = B
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Store arguments in callee-saved regs
    movq %rdi, %r12      # tsteps
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A
    movq %rcx, %r15      # B
    
    # Precompute n*n
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %rbx      # rbx = n*n (in units of elements)
    
    # Load 0.125 constant
    lea (.const_data)(%rip), %rax
    movsd (%rax), %xmm15  # xmm15 = 0.125
    
    # Timestep loop
    xorq %r8, %r8        # t = 0
.timestep_loop:
    cmpq %r12, %r8
    jge .all_done
    
    # ========== Phase 1: B[i,j,k] = f(A) ==========
    movq $1, %r9         # i = 1
.phase1_i_loop:
    movq %r13, %rax
    decq %rax            # rax = n-1
    cmpq %rax, %r9
    jge .phase2_start
    
    movq $1, %r10        # j = 1
.phase1_j_loop:
    movq %r13, %rax
    decq %rax
    cmpq %rax, %r10
    jge .phase1_i_inc
    
    movq $1, %r11        # k = 1
.phase1_k_loop:
    movq %r13, %rax
    decq %rax
    cmpq %rax, %r11
    jge .phase1_j_inc
    
    # Compute index = (i*n + j)*n + k
    movq %r9, %rcx
    imulq %r13, %rcx     # i*n
    addq %r10, %rcx      # i*n + j
    imulq %r13, %rcx     # (i*n + j)*n
    addq %r11, %rcx      # (i*n + j)*n + k
    
    # Load A values
    movsd (%r14, %rcx, 8), %xmm0   # A[i,j,k]
    
    movq %rcx, %rsi
    addq %rbx, %rsi      # index + n*n for i+1
    movsd (%r14, %rsi, 8), %xmm1   # A[i+1,j,k]
    
    movq %rcx, %rsi
    subq %rbx, %rsi      # index - n*n for i-1
    movsd (%r14, %rsi, 8), %xmm2   # A[i-1,j,k]
    
    movq %rcx, %rsi
    addq %r13, %rsi      # index + n for j+1
    movsd (%r14, %rsi, 8), %xmm3   # A[i,j+1,k]
    
    movq %rcx, %rsi
    subq %r13, %rsi      # index - n for j-1
    movsd (%r14, %rsi, 8), %xmm4   # A[i,j-1,k]
    
    movq %rcx, %rsi
    incq %rsi            # index + 1 for k+1
    movsd (%r14, %rsi, 8), %xmm5   # A[i,j,k+1]
    
    movq %rcx, %rsi
    decq %rsi            # index - 1 for k-1
    movsd (%r14, %rsi, 8), %xmm6   # A[i,j,k-1]
    
    # Compute components
    movsd %xmm0, %xmm7           # Save A[i,j,k]
    
    # Component 1: 0.125*(A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k])
    addsd %xmm2, %xmm1           # xmm1 = A[i+1,j,k] + A[i-1,j,k]
    addsd %xmm0, %xmm0           # xmm0 = 2*A[i,j,k]
    subsd %xmm0, %xmm1           # xmm1 = (...) - 2*A[i,j,k]
    mulsd %xmm15, %xmm1          # xmm1 *= 0.125
    
    # Component 2: 0.125*(A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k])
    addsd %xmm4, %xmm3           # xmm3 = A[i,j+1,k] + A[i,j-1,k]
    movsd %xmm7, %xmm0           # xmm0 = A[i,j,k]
    addsd %xmm0, %xmm0           # xmm0 = 2*A[i,j,k]
    subsd %xmm0, %xmm3           # xmm3 = (...) - 2*A[i,j,k]
    mulsd %xmm15, %xmm3          # xmm3 *= 0.125
    
    # Component 3: 0.125*(A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1])
    addsd %xmm6, %xmm5           # xmm5 = A[i,j,k+1] + A[i,j,k-1]
    movsd %xmm7, %xmm0           # xmm0 = A[i,j,k]
    addsd %xmm0, %xmm0           # xmm0 = 2*A[i,j,k]
    subsd %xmm0, %xmm5           # xmm5 = (...) - 2*A[i,j,k]
    mulsd %xmm15, %xmm5          # xmm5 *= 0.125
    
    # Sum: xmm1 + xmm3 + xmm5 + A[i,j,k]
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm7, %xmm1
    
    # Store B[i,j,k] = result
    movsd %xmm1, (%r15, %rcx, 8)
    
    incq %r11
    jmp .phase1_k_loop
    
.phase1_j_inc:
    incq %r10
    jmp .phase1_j_loop
    
.phase1_i_inc:
    incq %r9
    jmp .phase1_i_loop
    
    # ========== Phase 2: A[i,j,k] = f(B) ==========
.phase2_start:
    movq $1, %r9         # i = 1
.phase2_i_loop:
    movq %r13, %rax
    decq %rax
    cmpq %rax, %r9
    jge .next_timestep
    
    movq $1, %r10        # j = 1
.phase2_j_loop:
    movq %r13, %rax
    decq %rax
    cmpq %rax, %r10
    jge .phase2_i_inc
    
    movq $1, %r11        # k = 1
.phase2_k_loop:
    movq %r13, %rax
    decq %rax
    cmpq %rax, %r11
    jge .phase2_j_inc
    
    # Compute index = (i*n + j)*n + k
    movq %r9, %rcx
    imulq %r13, %rcx
    addq %r10, %rcx
    imulq %r13, %rcx
    addq %r11, %rcx
    
    # Load B values
    movsd (%r15, %rcx, 8), %xmm0
    
    movq %rcx, %rsi
    addq %rbx, %rsi
    movsd (%r15, %rsi, 8), %xmm1
    
    movq %rcx, %rsi
    subq %rbx, %rsi
    movsd (%r15, %rsi, 8), %xmm2
    
    movq %rcx, %rsi
    addq %r13, %rsi
    movsd (%r15, %rsi, 8), %xmm3
    
    movq %rcx, %rsi
    subq %r13, %rsi
    movsd (%r15, %rsi, 8), %xmm4
    
    movq %rcx, %rsi
    incq %rsi
    movsd (%r15, %rsi, 8), %xmm5
    
    movq %rcx, %rsi
    decq %rsi
    movsd (%r15, %rsi, 8), %xmm6
    
    # Compute components (same as Phase 1 but using B values)
    movsd %xmm0, %xmm7
    
    addsd %xmm2, %xmm1
    addsd %xmm0, %xmm0
    subsd %xmm0, %xmm1
    mulsd %xmm15, %xmm1
    
    addsd %xmm4, %xmm3
    movsd %xmm7, %xmm0
    addsd %xmm0, %xmm0
    subsd %xmm0, %xmm3
    mulsd %xmm15, %xmm3
    
    addsd %xmm6, %xmm5
    movsd %xmm7, %xmm0
    addsd %xmm0, %xmm0
    subsd %xmm0, %xmm5
    mulsd %xmm15, %xmm5
    
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm7, %xmm1
    
    # Store A[i,j,k] = result
    movsd %xmm1, (%r14, %rcx, 8)
    
    incq %r11
    jmp .phase2_k_loop
    
.phase2_j_inc:
    incq %r10
    jmp .phase2_j_loop
    
.phase2_i_inc:
    incq %r9
    jmp .phase2_i_loop
    
.next_timestep:
    incq %r8
    jmp .timestep_loop
    
.all_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.const_data:
    .double 0.125
