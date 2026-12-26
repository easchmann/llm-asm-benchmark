# x86-64 assembly implementation of heat3d
# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

.globl heat3d
.text
heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    
    # Check if tsteps <= 0
    test %r12, %r12
    jle .heat3d_done
    
    # Check if n < 3
    cmp $3, %r13
    jl .heat3d_done
    
    # Compute n^2 for use as strides
    mov %r13, %rax
    imul %r13, %rax       # rax = n*n
    
    # Main time step loop
    xor %rbx, %rbx        # rbx = step counter
    
.heat3d_step_loop:
    cmp %rbx, %r12
    jle .heat3d_done
    
    # Update B from A, then A from B
    # First: B = A + 0.125 * (D_i A + D_j A + D_k A)
    
    mov $1, %r8           # i = 1
.heat3d_i_loop:
    cmp %r13, %r8
    jge .heat3d_swap
    
    mov $1, %r9           # j = 1
.heat3d_j_loop:
    cmp %r13, %r9
    jge .heat3d_i_next
    
    mov $1, %r10          # k = 1
.heat3d_k_loop:
    cmp %r13, %r10
    jge .heat3d_j_next
    
    # Compute index for (i, j, k): (i*n + j)*n + k
    mov %r8, %r11
    imul %r13, %r11       # r11 = i*n
    add %r9, %r11         # r11 = i*n + j
    imul %r13, %r11       # r11 = (i*n + j)*n
    add %r10, %r11        # r11 = (i*n + j)*n + k
    
    # Load A[i,j,k]
    movsd (%r14, %r11, 8), %xmm0
    
    # Compute D_i A = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    # A[i+1,j,k] index: ((i+1)*n + j)*n + k = (i*n + j)*n + k + n^2
    movsd (%r14, %r11, 8), %xmm1
    movsd %xmm1, %xmm2
    addsd %xmm2, %xmm2   # 2*A[i,j,k]
    
    mov %r11, %rax
    add %r13, %rax
    imul $8, %rax
    movsd (%r14, %rax), %xmm3  # A[i+1,j,k]
    subsd %xmm2, %xmm3
    
    mov %r11, %rax
    sub %r13, %rax
    imul $8, %rax
    movsd (%r14, %rax), %xmm4  # A[i-1,j,k]
    addsd %xmm4, %xmm3   # D_i A
    
    # Compute D_j A = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    movsd (%r14, %r11, 8), %xmm4
    addsd %xmm4, %xmm4   # 2*A[i,j,k]
    
    mov %r11, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%r14, %rax), %xmm5  # A[i,j+1,k]
    subsd %xmm4, %xmm5
    
    mov %r11, %rax
    sub $1, %rax
    imul $8, %rax
    movsd (%r14, %rax), %xmm4  # A[i,j-1,k]
    addsd %xmm4, %xmm5   # D_j A
    
    # Compute D_k A = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    movsd (%r14, %r11, 8), %xmm4
    addsd %xmm4, %xmm4   # 2*A[i,j,k]
    
    mov %r11, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%r14, %rax), %xmm6  # A[i,j,k+1]
    subsd %xmm4, %xmm6
    
    mov %r11, %rax
    sub $1, %rax
    imul $8, %rax
    movsd (%r14, %rax), %xmm4  # A[i,j,k-1]
    addsd %xmm4, %xmm6   # D_k A
    
    # Sum all three differences
    addsd %xmm5, %xmm3
    addsd %xmm6, %xmm3
    
    # Multiply by 0.125 = 1/8
    movsd .LC0(%rip), %xmm4
    mulsd %xmm4, %xmm3
    
    # Add to A[i,j,k]
    addsd %xmm0, %xmm3
    
    # Store in B[i,j,k]
    movsd %xmm3, (%r15, %r11, 8)
    
    inc %r10
    jmp .heat3d_k_loop
    
.heat3d_j_next:
    inc %r9
    jmp .heat3d_j_loop
    
.heat3d_i_next:
    inc %r8
    jmp .heat3d_i_loop
    
.heat3d_swap:
    # Swap A and B pointers
    mov %r14, %rax
    mov %r15, %r14
    mov %rax, %r15
    
    inc %rbx
    jmp .heat3d_step_loop
    
.heat3d_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.section .rodata
.LC0:
    .double 0.125
