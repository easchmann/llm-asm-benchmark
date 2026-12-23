.globl heat3d
.text

# heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B

heat3d:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    # Save parameters
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13     # r13 = n
    mov %rdx, %r14     # r14 = A
    mov %rcx, %r15     # r15 = B
    
    # Precompute n*n
    mov %r13, %rax
    imul %r13, %rax    # rax = n*n
    mov %rax, -8(%rbp) # store n*n on stack
    
    xor %r8, %r8       # r8 = step counter
    
.step_loop:
    cmp %r12, %r8
    jge .done
    
    # First half: B = A + 0.125 * laplacian(A)
    # Loop over i,j,k where 1 <= i,j,k <= n-2
    
    mov $1, %r9        # i = 1
.loop_i:
    mov %r13, %rax
    sub $1, %rax       # rax = n-1
    cmp %rax, %r9
    jge .step_loop_next
    
    mov $1, %r10       # j = 1
.loop_j:
    cmp %rax, %r10
    jge .loop_i_next
    
    mov $1, %r11       # k = 1
.loop_k:
    cmp %rax, %r11
    jge .loop_j_next
    
    # Compute index for (i,j,k)
    # idx = (i*n + j)*n + k
    mov %r9, %rbx
    imul %r13, %rbx    # rbx = i*n
    add %r10, %rbx     # rbx = i*n + j
    imul %r13, %rbx    # rbx = (i*n + j)*n
    add %r11, %rbx     # rbx = (i*n + j)*n + k
    
    # Load A[i,j,k]
    movsd (%r14,%rbx,8), %xmm0
    
    # Compute Laplacian: sum of three directions
    xorpd %xmm1, %xmm1  # xmm1 = accumulator for laplacian
    
    # Direction i (axis 0)
    # A[i-1,j,k]
    mov %r9, %rcx
    sub $1, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r14,%rcx,8), %xmm2
    
    # A[i+1,j,k]
    mov %r9, %rcx
    add $1, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r14,%rcx,8), %xmm3
    
    # A[i-1,j,k] + A[i+1,j,k] - 2*A[i,j,k]
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    # Direction j (axis 1)
    # A[i,j-1,k]
    mov %r9, %rcx
    imul %r13, %rcx
    mov %r10, %rdx
    sub $1, %rdx
    add %rdx, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r14,%rcx,8), %xmm2
    
    # A[i,j+1,k]
    mov %r9, %rcx
    imul %r13, %rcx
    mov %r10, %rdx
    add $1, %rdx
    add %rdx, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r14,%rcx,8), %xmm3
    
    # A[i,j-1,k] + A[i,j+1,k] - 2*A[i,j,k]
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    # Direction k (axis 2)
    # A[i,j,k-1]
    mov %r9, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    mov %r11, %rdx
    sub $1, %rdx
    add %rdx, %rcx
    movsd (%r14,%rcx,8), %xmm2
    
    # A[i,j,k+1]
    mov %r9, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    mov %r11, %rdx
    add $1, %rdx
    add %rdx, %rcx
    movsd (%r14,%rcx,8), %xmm3
    
    # A[i,j,k-1] + A[i,j,k+1] - 2*A[i,j,k]
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    # Multiply laplacian by 0.125
    movsd .const_0125(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # B[i,j,k] = A[i,j,k] + laplacian
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r15,%rbx,8)
    
    inc %r11
    jmp .loop_k
    
.loop_j_next:
    inc %r10
    jmp .loop_j
    
.loop_i_next:
    inc %r9
    jmp .loop_i
    
.step_loop_next:
    # Second half: A = B + 0.125 * laplacian(B)
    
    mov $1, %r9        # i = 1
.loop_i2:
    mov %r13, %rax
    sub $1, %rax
    cmp %rax, %r9
    jge .next_step
    
    mov $1, %r10       # j = 1
.loop_j2:
    cmp %rax, %r10
    jge .loop_i2_next
    
    mov $1, %r11       # k = 1
.loop_k2:
    cmp %rax, %r11
    jge .loop_j2_next
    
    # Compute index for (i,j,k)
    mov %r9, %rbx
    imul %r13, %rbx
    add %r10, %rbx
    imul %r13, %rbx
    add %r11, %rbx
    
    # Load B[i,j,k]
    movsd (%r15,%rbx,8), %xmm0
    
    # Compute Laplacian
    xorpd %xmm1, %xmm1
    
    # Direction i
    mov %r9, %rcx
    sub $1, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r15,%rcx,8), %xmm2
    
    mov %r9, %rcx
    add $1, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r15,%rcx,8), %xmm3
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    # Direction j
    mov %r9, %rcx
    imul %r13, %rcx
    mov %r10, %rdx
    sub $1, %rdx
    add %rdx, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r15,%rcx,8), %xmm2
    
    mov %r9, %rcx
    imul %r13, %rcx
    mov %r10, %rdx
    add $1, %rdx
    add %rdx, %rcx
    imul %r13, %rcx
    add %r11, %rcx
    movsd (%r15,%rcx,8), %xmm3
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    # Direction k
    mov %r9, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    mov %r11, %rdx
    sub $1, %rdx
    add %rdx, %rcx
    movsd (%r15,%rcx,8), %xmm2
    
    mov %r9, %rcx
    imul %r13, %rcx
    add %r10, %rcx
    imul %r13, %rcx
    mov %r11, %rdx
    add $1, %rdx
    add %rdx, %rcx
    movsd (%r15,%rcx,8), %xmm3
    
    addsd %xmm3, %xmm2
    movsd %xmm0, %xmm3
    addsd %xmm3, %xmm3
    subsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    # Multiply by 0.125
    movsd .const_0125(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # A[i,j,k] = B[i,j,k] + laplacian
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r14,%rbx,8)
    
    inc %r11
    jmp .loop_k2
    
.loop_j2_next:
    inc %r10
    jmp .loop_j2
    
.loop_i2_next:
    inc %r9
    jmp .loop_i2
    
.next_step:
    inc %r8
    jmp .step_loop
    
.done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

.section .rodata
.const_0125:
    .double 0.125
