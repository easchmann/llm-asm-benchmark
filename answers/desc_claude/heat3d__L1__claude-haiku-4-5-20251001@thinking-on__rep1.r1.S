.globl heat3d
heat3d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12            # r12 = tsteps
    movq %rsi, %r13            # r13 = n
    movq %rdx, %r14            # r14 = A
    movq %rcx, %r15            # r15 = B
    
    # Pre-compute n^2 for index calculations
    movq %r13, %rax
    imulq %r13, %rax           # rax = n*n
    movq %rax, %r8             # r8 = n^2
    
    xorq %r11, %r11            # r11 = timestep counter
    
.tstep_loop:
    cmpq %r12, %r11
    jge .exit
    
    # Phase 1: B[i,j,k] = f(A[i,j,k])
    movq $1, %rax              # i = 1
.p1_i:
    movq %r13, %rbx
    decq %rbx                  # rbx = n-1
    cmpq %rbx, %rax
    jge .p1_done
    
    movq $1, %rbx              # j = 1
.p1_j:
    movq %r13, %rcx
    decq %rcx
    cmpq %rcx, %rbx
    jge .p1_i_inc
    
    movq $1, %rcx              # k = 1
.p1_k:
    movq %r13, %rdx
    decq %rdx
    cmpq %rdx, %rcx
    jge .p1_j_inc
    
    # Calculate index: (i*n + j)*n + k
    movq %rax, %r9
    imulq %r13, %r9            # r9 = i*n
    addq %rbx, %r9             # r9 = i*n + j
    imulq %r13, %r9            # r9 = (i*n + j)*n
    addq %rcx, %r9             # r9 = (i*n + j)*n + k
    
    # Load A[i,j,k]
    movsd (%r14, %r9, 8), %xmm0
    
    # i dimension: A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    movq %r9, %r10
    addq %r8, %r10             # Index for i+1
    movsd (%r14, %r10, 8), %xmm1
    
    movq %r9, %r10
    subq %r8, %r10             # Index for i-1
    movsd (%r14, %r10, 8), %xmm2
    
    addsd %xmm2, %xmm1         # xmm1 = A[i+1] + A[i-1]
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3         # xmm3 = 2*A[i,j,k]
    subsd %xmm3, %xmm1         # xmm1 = i contribution
    
    # j dimension: A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    movq %r9, %r10
    addq %r13, %r10            # Index for j+1
    movsd (%r14, %r10, 8), %xmm2
    
    movq %r9, %r10
    subq %r13, %r10            # Index for j-1
    movsd (%r14, %r10, 8), %xmm3
    
    addsd %xmm3, %xmm2         # xmm2 = A[j+1] + A[j-1]
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2         # xmm2 = j contribution
    
    # k dimension: A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    movq %r9, %r10
    addq $1, %r10              # Index for k+1
    movsd (%r14, %r10, 8), %xmm3
    
    movq %r9, %r10
    subq $1, %r10              # Index for k-1
    movsd (%r14, %r10, 8), %xmm4
    
    addsd %xmm4, %xmm3         # xmm3 = A[k+1] + A[k-1]
    movsd %xmm0, %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm3         # xmm3 = k contribution
    
    # Sum all stencil contributions
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # Multiply by 0.125
    movsd heat3d_factor(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # B[i,j,k] = A[i,j,k] + 0.125 * stencil
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r15, %r9, 8)
    
    incq %rcx
    jmp .p1_k
    
.p1_j_inc:
    incq %rbx
    jmp .p1_j
    
.p1_i_inc:
    incq %rax
    jmp .p1_i
    
.p1_done:
    # Phase 2: A[i,j,k] = f(B[i,j,k])
    movq $1, %rax              # i = 1
.p2_i:
    movq %r13, %rbx
    decq %rbx
    cmpq %rbx, %rax
    jge .next_tstep
    
    movq $1, %rbx              # j = 1
.p2_j:
    movq %r13, %rcx
    decq %rcx
    cmpq %rcx, %rbx
    jge .p2_i_inc
    
    movq $1, %rcx              # k = 1
.p2_k:
    movq %r13, %rdx
    decq %rdx
    cmpq %rdx, %rcx
    jge .p2_j_inc
    
    # Calculate index
    movq %rax, %r9
    imulq %r13, %r9
    addq %rbx, %r9
    imulq %r13, %r9
    addq %rcx, %r9
    
    # Load B[i,j,k]
    movsd (%r15, %r9, 8), %xmm0
    
    # i dimension (using B)
    movq %r9, %r10
    addq %r8, %r10
    movsd (%r15, %r10, 8), %xmm1
    
    movq %r9, %r10
    subq %r8, %r10
    movsd (%r15, %r10, 8), %xmm2
    
    addsd %xmm2, %xmm1
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm1
    
    # j dimension
    movq %r9, %r10
    addq %r13, %r10
    movsd (%r15, %r10, 8), %xmm2
    
    movq %r9, %r10
    subq %r13, %r10
    movsd (%r15, %r10, 8), %xmm3
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    
    # k dimension
    movq %r9, %r10
    addq $1, %r10
    movsd (%r15, %r10, 8), %xmm3
    
    movq %r9, %r10
    subq $1, %r10
    movsd (%r15, %r10, 8), %xmm4
    
    addsd %xmm4, %xmm3
    movsd %xmm0, %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm3
    
    # Sum all
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # Multiply by 0.125
    movsd heat3d_factor(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # A[i,j,k] = B[i,j,k] + 0.125 * stencil
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r14, %r9, 8)
    
    incq %rcx
    jmp .p2_k
    
.p2_j_inc:
    incq %rbx
    jmp .p2_j
    
.p2_i_inc:
    incq %rax
    jmp .p2_i
    
.next_tstep:
    incq %r11
    jmp .tstep_loop
    
.exit:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .rodata
heat3d_factor: .double 0.125
