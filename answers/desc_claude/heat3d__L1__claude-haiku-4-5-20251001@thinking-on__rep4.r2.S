.section .rodata
.align 8
const_0_125: .double 0.125
const_0_25: .double 0.25

.text
.align 16
.globl heat3d
heat3d:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    
    testq %rdi, %rdi
    jle .done
    
    movq %rdi, %r15       # tsteps
    movq %rsi, %r14       # n
    movq %rdx, %r13       # A
    movq %rcx, %r12       # B
    
    # Load constants
    movsd const_0_125(%rip), %xmm14
    movsd const_0_25(%rip), %xmm15
    
.ts_loop:
    # Pass 1: B[i,j,k] = 0.25*A[i,j,k] + 0.125*(sum of 6 neighbors)
    movq $1, %r8
    
.i_loop_1:
    movq %r14, %rax
    subq $1, %rax         # rax = n - 1
    cmpq %rax, %r8
    jge .pass1_done
    
    movq $1, %r9
    
.j_loop_1:
    cmpq %rax, %r9
    jge .j_done_1
    
    movq $1, %rcx
    
.k_loop_1:
    cmpq %rax, %rcx
    jge .k_done_1
    
    # Compute element index: (i*n + j)*n + k
    movq %r8, %rbx
    imulq %r14, %rbx
    addq %r9, %rbx
    imulq %r14, %rbx
    addq %rcx, %rbx
    
    # Get pointers to A[i,j,k]
    leaq (%r13, %rbx, 8), %r10
    leaq (%r12, %rbx, 8), %r11
    
    # Load A[i,j,k]
    movsd (%r10), %xmm0
    
    # Sum the 6 neighbors
    xorpd %xmm1, %xmm1   # Clear xmm1
    
    # Strides
    movq %r14, %rax
    imulq %r14, %rax     # rax = n*n (stride for i)
    leaq (%r13, %rax, 8), %r10  # pointer to A[i+1,j,k]
    
    movq %rbx, %rdx
    addq %r14, %rdx      # Add n (stride for j)
    leaq (%r13, %rdx, 8), %r10  # pointer to A[i,j+1,k]
    
    # A[i+1,j,k]
    movq %rbx, %rdx
    movq %r14, %rax
    imulq %r14, %rax
    addq %rax, %rdx
    addsd (%r13, %rdx, 8), %xmm1
    
    # A[i-1,j,k]
    movq %rbx, %rdx
    movq %r14, %rax
    imulq %r14, %rax
    subq %rax, %rdx
    addsd (%r13, %rdx, 8), %xmm1
    
    # A[i,j+1,k]
    movq %rbx, %rdx
    addq %r14, %rdx
    addsd (%r13, %rdx, 8), %xmm1
    
    # A[i,j-1,k]
    movq %rbx, %rdx
    subq %r14, %rdx
    addsd (%r13, %rdx, 8), %xmm1
    
    # A[i,j,k+1]
    addsd 8(%r13, %rbx, 8), %xmm1
    
    # A[i,j,k-1]
    addsd -8(%r13, %rbx, 8), %xmm1
    
    # B[i,j,k] = 0.25*A[i,j,k] + 0.125*sum
    movsd %xmm0, %xmm2
    mulsd %xmm15, %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm14, %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm2, (%r12, %rbx, 8)
    
    incq %rcx
    jmp .k_loop_1
    
.k_done_1:
    incq %r9
    jmp .j_loop_1
    
.j_done_1:
    incq %r8
    jmp .i_loop_1
    
.pass1_done:
    
    # Pass 2: A[i,j,k] = 0.25*B[i,j,k] + 0.125*(sum of 6 neighbors from B)
    movq $1, %r8
    
.i_loop_2:
    movq %r14, %rax
    subq $1, %rax
    cmpq %rax, %r8
    jge .pass2_done
    
    movq $1, %r9
    
.j_loop_2:
    cmpq %rax, %r9
    jge .j_done_2
    
    movq $1, %rcx
    
.k_loop_2:
    cmpq %rax, %rcx
    jge .k_done_2
    
    # Compute element index: (i*n + j)*n + k
    movq %r8, %rbx
    imulq %r14, %rbx
    addq %r9, %rbx
    imulq %r14, %rbx
    addq %rcx, %rbx
    
    # Load B[i,j,k]
    movsd (%r12, %rbx, 8), %xmm0
    
    # Sum the 6 neighbors
    xorpd %xmm1, %xmm1
    
    # B[i+1,j,k]
    movq %rbx, %rdx
    movq %r14, %rax
    imulq %r14, %rax
    addq %rax, %rdx
    addsd (%r12, %rdx, 8), %xmm1
    
    # B[i-1,j,k]
    movq %rbx, %rdx
    movq %r14, %rax
    imulq %r14, %rax
    subq %rax, %rdx
    addsd (%r12, %rdx, 8), %xmm1
    
    # B[i,j+1,k]
    movq %rbx, %rdx
    addq %r14, %rdx
    addsd (%r12, %rdx, 8), %xmm1
    
    # B[i,j-1,k]
    movq %rbx, %rdx
    subq %r14, %rdx
    addsd (%r12, %rdx, 8), %xmm1
    
    # B[i,j,k+1]
    addsd 8(%r12, %rbx, 8), %xmm1
    
    # B[i,j,k-1]
    addsd -8(%r12, %rbx, 8), %xmm1
    
    # A[i,j,k] = 0.25*B[i,j,k] + 0.125*sum
    movsd %xmm0, %xmm2
    mulsd %xmm15, %xmm2
    movsd %xmm1, %xmm3
    mulsd %xmm14, %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm2, (%r13, %rbx, 8)
    
    incq %rcx
    jmp .k_loop_2
    
.k_done_2:
    incq %r9
    jmp .j_loop_2
    
.j_done_2:
    incq %r8
    jmp .i_loop_2
    
.pass2_done:
    
    decq %r15
    jnz .ts_loop
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
