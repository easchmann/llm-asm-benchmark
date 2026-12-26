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
    sub $32, %rsp
    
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
    
    # Compute n^2
    mov %r13, %rax
    imul %r13, %rax       # rax = n*n
    mov %rax, -8(%rbp)    # Save n^2 on stack
    
    # Main time step loop
    xor %rbx, %rbx        # rbx = step counter
    
.heat3d_step_loop:
    cmp %rbx, %r12
    jge .heat3d_done
    
    mov $1, %r8           # i = 1
.heat3d_i_loop:
    mov %r13, %rax
    sub $1, %rax
    cmp %r8, %rax
    jl .heat3d_swap
    
    mov $1, %r9           # j = 1
.heat3d_j_loop:
    mov %r13, %rax
    sub $1, %rax
    cmp %r9, %rax
    jl .heat3d_i_next
    
    mov $1, %r10          # k = 1
.heat3d_k_loop:
    mov %r13, %rax
    sub $1, %rax
    cmp %r10, %rax
    jl .heat3d_j_next
    
    # Compute index for (i, j, k): (i*n + j)*n + k
    mov %r8, %r11
    imul %r13, %r11       # r11 = i*n
    add %r9, %r11         # r11 = i*n + j
    imul %r13, %r11       # r11 = (i*n + j)*n
    add %r10, %r11        # r11 = (i*n + j)*n + k
    
    mov -8(%rbp), %rax    # rax = n^2
    
    # Load A[i,j,k]
    movsd (%r14, %r11, 8), %xmm0
    
    # Compute D_i A = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    # offset for next i-plane: n^2 * 8 bytes
    mov %rax, %rcx
    shl $3, %rcx          # rcx = n^2 * 8 (bytes)
    
    movsd (%r14, %r11, 8), %xmm1  # A[i,j,k]
    addsd %xmm1, %xmm1            # 2*A[i,j,k]
    
    mov %r11, %rdx
    add %rax, %rdx        # rdx = index + n^2
    movsd (%r14, %rdx, 8), %xmm2  # A[i+1,j,k]
    
    mov %r11, %rdx
    sub %rax, %rdx        # rdx = index - n^2
    movsd (%r14, %rdx, 8), %xmm3  # A[i-1,j,k]
    
    addsd %xmm3, %xmm2            # A[i+1] + A[i-1]
    subsd %xmm1, %xmm2            # D_i A
    mov %xmm2, %xmm4              # save in xmm4
    
    # Compute D_j A = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    movsd (%r14, %r11, 8), %xmm1  # A[i,j,k]
    addsd %xmm1, %xmm1            # 2*A[i,j,k]
    
    mov %r11, %rdx
    add %r13, %rdx        # rdx = index + n (j+1)
    movsd (%r14, %rdx, 8), %xmm2  # A[i,j+1,k]
    
    mov %r11, %rdx
    sub %r13, %rdx        # rdx = index - n (j-1)
    movsd (%r14, %rdx, 8), %xmm3  # A[i,j-1,k]
    
    addsd %xmm3, %xmm2            # A[j+1] + A[j-1]
    subsd %xmm1, %xmm2            # D_j A
    addsd %xmm2, %xmm4            # add to running sum
    
    # Compute D_k A = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    movsd (%r14, %r11, 8), %xmm1  # A[i,j,k]
    addsd %xmm1, %xmm1            # 2*A[i,j,k]
    
    mov %r11, %rdx
    add $1, %rdx          # rdx = index + 1 (k+1)
    movsd (%r14, %rdx, 8), %xmm2  # A[i,j,k+1]
    
    mov %r11, %rdx
    sub $1, %rdx          # rdx = index - 1 (k-1)
    movsd (%r14, %rdx, 8), %xmm3  # A[i,j,k-1]
    
    addsd %xmm3, %xmm2            # A[k+1] + A[k-1]
    subsd %xmm1, %xmm2            # D_k A
    addsd %xmm2, %xmm4            # add to running sum in xmm4
    
    # Multiply by 0.125 = 1/8
    movsd .LC0(%rip), %xmm1
    mulsd %xmm1, %xmm4
    
    # Add to A[i,j,k]
    addsd %xmm0, %xmm4
    
    # Store in B[i,j,k]
    movsd %xmm4, (%r15, %r11, 8)
    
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
    add $32, %rsp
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
