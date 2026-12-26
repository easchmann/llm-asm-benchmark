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
    
    movq %r13, %rbx
    imulq %r13, %rbx           # rbx = n*n
    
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
    
    # Compute index: (i*n + j)*n + k
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    
    # Load A[i,j,k]
    movsd (%r14, %rax, 8), %xmm0
    
    # Compute stencil sum
    pxor %xmm1, %xmm1         # sum = 0
    
    # D_i component: A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    movq %r9, %rdx
    addq $1, %rdx
    imulq %r13, %rdx
    addq %r10, %rdx
    imulq %r13, %rdx
    addq %r11, %rdx
    movsd (%r14, %rdx, 8), %xmm2
    
    movq %r9, %rdx
    subq $1, %rdx
    imulq %r13, %rdx
    addq %r10, %rdx
    imulq %r13, %rdx
    addq %r11, %rdx
    movsd (%r14, %rdx, 8), %xmm3
    
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # D_j component: A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    movq %r9, %rdx
    imulq %r13, %rdx
    movq %r10, %rcx
    addq $1, %rcx
    addq %rcx, %rdx
    imulq %r13, %rdx
    addq %r11, %rdx
    movsd (%r14, %rdx, 8), %xmm2
    
    movq %r9, %rdx
    imulq %r13, %rdx
    movq %r10, %rcx
    subq $1, %rcx
    addq %rcx, %rdx
    imulq %r13, %rdx
    addq %r11, %rdx
    movsd (%r14, %rdx, 8), %xmm3
    
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # D_k component: A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    movq %r9, %rdx
    imulq %r13, %rdx
    addq %r10, %rdx
    imulq %r13, %rdx
    movq %r11, %rcx
    addq $1, %rcx
    addq %rcx, %rdx
    movsd (%r14, %rdx, 8), %xmm2
    
    movq %r9, %rdx
    imulq %r13, %rdx
    addq %r10, %rdx
    imulq %r13, %rdx
    movq %r11, %rcx
    subq $1, %rcx
    addq %rcx, %rdx
    movsd (%r14, %rdx, 8), %xmm3
    
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    
    # B[i,j,k] = A[i,j,k] + 0.125 * sum
    movsd .const_0125(%rip), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    movq %r9, %rax
    imulq %r13, %rax
    addq %r10, %rax
    imulq %r13, %rax
    addq %r11, %rax
    movsd %xmm0, (%r15, %rax, 8)
    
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
