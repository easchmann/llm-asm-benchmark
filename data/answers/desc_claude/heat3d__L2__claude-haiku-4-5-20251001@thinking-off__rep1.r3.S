.globl heat3d
.text

heat3d:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12            # r12 = tsteps
    movq %rsi, %r13            # r13 = n
    movq %rdx, %r14            # r14 = A
    movq %rcx, %r15            # r15 = B
    
    cmpq $0, %r12
    jle .done
    
    xorq %r8, %r8              # timestep counter
    
.tstep_loop:
    cmpq %r12, %r8
    jge .done
    
    # A -> B update
    movq $1, %r9              # i
.i_loop_ab:
    cmpq %r13, %r9
    jge .swap_arrays
    
    movq $1, %r10              # j
.j_loop_ab:
    cmpq %r13, %r10
    jge .i_inc_ab
    
    movq $1, %r11              # k
.k_loop_ab:
    cmpq %r13, %r11
    jge .j_inc_ab
    
    # Compute base index: (i*n + j)*n + k
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    
    # Load A[i,j,k]
    movsd (%r14, %rax, 8), %xmm0
    
    # Initialize sum to 0
    pxor %xmm1, %xmm1
    
    # D_i component: A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    # Index for i+1: ((i+1)*n + j)*n + k = (i*n + j)*n + k + n*n
    movq %rax, %rdx
    addq %r13, %rdx
    imulq %r13, %rdx
    addq %r11, %rdx
    movsd (%r14, %rdx, 8), %xmm2    # A[i+1,j,k]
    
    # Index for i-1: ((i-1)*n + j)*n + k = (i*n + j)*n + k - n*n
    movq %rax, %rdx
    subq %r13, %rdx
    imulq %r13, %rdx
    addq %r11, %rdx
    movsd (%r14, %rdx, 8), %xmm3    # A[i-1,j,k]
    
    # sum += A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd .const_2(%rip), %xmm4
    mulsd %xmm0, %xmm4
    subsd %xmm4, %xmm1
    
    # D_j component: A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    # Index for j+1: (i*n + (j+1))*n + k = (i*n + j)*n + k + n
    movq %rax, %rdx
    addq %r13, %rdx
    movsd (%r14, %rdx, 8), %xmm2    # A[i,j+1,k]
    
    # Index for j-1: (i*n + (j-1))*n + k = (i*n + j)*n + k - n
    movq %rax, %rdx
    subq %r13, %rdx
    movsd (%r14, %rdx, 8), %xmm3    # A[i,j-1,k]
    
    # sum += A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd .const_2(%rip), %xmm4
    mulsd %xmm0, %xmm4
    subsd %xmm4, %xmm1
    
    # D_k component: A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    # Index for k+1: (i*n + j)*n + (k+1) = (i*n + j)*n + k + 1
    movq %rax, %rdx
    addq $1, %rdx
    movsd (%r14, %rdx, 8), %xmm2    # A[i,j,k+1]
    
    # Index for k-1: (i*n + j)*n + (k-1) = (i*n + j)*n + k - 1
    movq %rax, %rdx
    subq $1, %rdx
    movsd (%r14, %rdx, 8), %xmm3    # A[i,j,k-1]
    
    # sum += A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd .const_2(%rip), %xmm4
    mulsd %xmm0, %xmm4
    subsd %xmm4, %xmm1
    
    # B[i,j,k] = A[i,j,k] + 0.125 * sum
    movsd .const_0125(%rip), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm0, %xmm2
    
    movsd %xmm2, (%r15, %rax, 8)
    
    addq $1, %r11
    jmp .k_loop_ab
    
.j_inc_ab:
    addq $1, %r10
    jmp .j_loop_ab
    
.i_inc_ab:
    addq $1, %r9
    jmp .i_loop_ab
    
.swap_arrays:
    movq %r14, %rax
    movq %r15, %r14
    movq %rax, %r15
    
    addq $1, %r8
    jmp .tstep_loop
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq

.section .rodata
.align 8
.const_0125:
    .double 0.125
.const_2:
    .double 2.0
