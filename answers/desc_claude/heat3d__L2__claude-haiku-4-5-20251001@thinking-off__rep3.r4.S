.globl heat3d
.text
heat3d:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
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
    
    # Compute n^2 and save on stack
    mov %r13, %rax
    imul %r13, %rax       # rax = n*n
    mov %rax, -8(%rbp)    # Save n^2 on stack
    
    # Main time step loop
    xor %r8d, %r8d        # r8 = step counter (use 32-bit to save REX prefix)
    
.heat3d_step_loop:
    cmp %r8, %r12
    jge .heat3d_done
    
    mov $1, %r9           # i = 1
.heat3d_i_loop:
    mov %r13, %rax
    sub $2, %rax          # rax = n - 2
    cmp %r9, %rax
    jl .heat3d_swap
    
    mov $1, %r10          # j = 1
.heat3d_j_loop:
    mov %r13, %rax
    sub $2, %rax          # rax = n - 2
    cmp %r10, %rax
    jl .heat3d_i_next
    
    mov $1, %r11          # k = 1
.heat3d_k_loop:
    mov %r13, %rax
    sub $2, %rax          # rax = n - 2
    cmp %r11, %rax
    jl .heat3d_j_next
    
    # Compute index for (i, j, k): (i*n + j)*n + k
    mov %r9, %rax
    imul %r13, %rax       # rax = i*n
    add %r10, %rax        # rax = i*n + j
    imul %r13, %rax       # rax = (i*n + j)*n
    add %r11, %rax        # rax = (i*n + j)*n + k
    
    mov -8(%rbp), %rbx    # rbx = n^2
    
    # Load A[i,j,k]
    movsd (%r14, %rax, 8), %xmm0
    
    # Compute D_i A = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    # A[i+1,j,k] is at offset + n^2
    # A[i-1,j,k] is at offset - n^2
    movsd (%r14, %rax, 8), %xmm1  # A[i,j,k]
    movsd %xmm1, %xmm7
    addsd %xmm7, %xmm7            # 2*A[i,j,k] in xmm7
    
    mov %rax, %rcx
    add %rbx, %rcx        # offset + n^2
    movsd (%r14, %rcx, 8), %xmm2  # A[i+1,j,k]
    
    mov %rax, %rcx
    sub %rbx, %rcx        # offset - n^2
    movsd (%r14, %rcx, 8), %xmm3  # A[i-1,j,k]
    
    addsd %xmm3, %xmm2            # A[i+1] + A[i-1]
    subsd %xmm7, %xmm2            # D_i A
    movsd %xmm2, %xmm4            # save in xmm4
    
    # Compute D_j A = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    # A[i,j+1,k] is at offset + n
    # A[i,j-1,k] is at offset - n
    movsd (%r14, %rax, 8), %xmm7
    addsd %xmm7, %xmm7            # 2*A[i,j,k]
    
    mov %rax, %rcx
    add %r13, %rcx        # offset + n
    movsd (%r14, %rcx, 8), %xmm2  # A[i,j+1,k]
    
    mov %rax, %rcx
    sub %r13, %rcx        # offset - n
    movsd (%r14, %rcx, 8), %xmm3  # A[i,j-1,k]
    
    addsd %xmm3, %xmm2            # A[j+1] + A[j-1]
    subsd %xmm7, %xmm2            # D_j A
    addsd %xmm2, %xmm4            # add to running sum
    
    # Compute D_k A = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    # A[i,j,k+1] is at offset + 1
    # A[i,j,k-1] is at offset - 1
    movsd (%r14, %rax, 8), %xmm7
    addsd %xmm7, %xmm7            # 2*A[i,j,k]
    
    mov %rax, %rcx
    add $1, %rcx          # offset + 1
    movsd (%r14, %rcx, 8), %xmm2  # A[i,j,k+1]
    
    mov %rax, %rcx
    sub $1, %rcx          # offset - 1
    movsd (%r14, %rcx, 8), %xmm3  # A[i,j,k-1]
    
    addsd %xmm3, %xmm2            # A[k+1] + A[k-1]
    subsd %xmm7, %xmm2            # D_k A
    addsd %xmm2, %xmm4            # add to running sum in xmm4
    
    # Multiply by 0.125 = 1/8
    movsd .LC0(%rip), %xmm1
    mulsd %xmm1, %xmm4
    
    # Add to A[i,j,k]: B[i,j,k] = A[i,j,k] + 0.125*(D_i + D_j + D_k)
    addsd %xmm0, %xmm4
    
    # Store in B[i,j,k]
    movsd %xmm4, (%r15, %rax, 8)
    
    inc %r11
    jmp .heat3d_k_loop
    
.heat3d_j_next:
    inc %r10
    jmp .heat3d_j_loop
    
.heat3d_i_next:
    inc %r9
    jmp .heat3d_i_loop
    
.heat3d_swap:
    # Swap A and B pointers
    mov %r14, %rcx
    mov %r15, %r14
    mov %rcx, %r15
    
    inc %r8
    jmp .heat3d_step_loop
    
.heat3d_done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
    
.section .rodata
.LC0:
    .double 0.125
