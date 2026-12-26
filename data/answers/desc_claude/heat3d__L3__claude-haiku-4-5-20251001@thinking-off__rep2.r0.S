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
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    # Save parameters
    mov %rdi, %r12      # r12 = tsteps
    mov %rsi, %r13     # r13 = n
    mov %rdx, %r14     # r14 = A
    mov %rcx, %r15     # r15 = B
    
    # Compute n*n for indexing
    mov %r13, %rax
    imul %r13, %rax    # rax = n*n
    mov %rax, -8(%rbp) # store n*n on stack
    
    xor %rbx, %rbx     # rbx = step counter
    
.step_loop:
    cmp %r12, %rbx
    jge .done
    
    # First half: B = A + 0.125 * laplacian(A)
    # Loop over i,j,k where 1 <= i,j,k <= n-2
    
    mov $1, %r8        # i = 1
.loop_i:
    cmp %r13, %r8
    jge .step_loop_next
    sub $1, %r13       # Compare with n-1
    cmp %r13, %r8
    add $1, %r13       # Restore n
    jge .step_loop_next
    
    mov $1, %r9        # j = 1
.loop_j:
    cmp %r13, %r9
    jge .loop_i_next
    sub $1, %r13
    cmp %r13, %r9
    add $1, %r13
    jge .loop_i_next
    
    mov $1, %r10       # k = 1
.loop_k:
    cmp %r13, %r10
    jge .loop_j_next
    sub $1, %r13
    cmp %r13, %r10
    add $1, %r13
    jge .loop_j_next
    
    # Compute indices
    # Current: (i*n + j)*n + k
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    
    # Load A[i,j,k]
    movsd (%r14,%rax,8), %xmm0
    
    # Compute laplacian at (i,j,k)
    # (A[i-1,j,k] - 2*A[i,j,k] + A[i+1,j,k]) * 0.125
    # + (A[i,j-1,k] - 2*A[i,j,k] + A[i,j+1,k]) * 0.125
    # + (A[i,j,k-1] - 2*A[i,j,k] + A[i,j,k+1]) * 0.125
    
    # i-1 direction
    mov %r8, %rax
    sub $1, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r14,%rax,8), %xmm1
    
    mov %r8, %rax
    add $1, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r14,%rax,8), %xmm2
    
    addsd %xmm2, %xmm1
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r14,%rax,8), %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    # j-1 direction
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    sub $1, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r14,%rax,8), %xmm3
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    add $1, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r14,%rax,8), %xmm4
    
    addsd %xmm4, %xmm3
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r14,%rax,8), %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm3
    addsd %xmm3, %xmm1
    
    # k-1 direction
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    sub $1, %rax
    movsd (%r14,%rax,8), %xmm3
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    add $1, %rax
    movsd (%r14,%rax,8), %xmm4
    
    addsd %xmm4, %xmm3
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r14,%rax,8), %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm3
    addsd %xmm3, %xmm1
    
    # Multiply laplacian by 0.125
    movsd .const_0125(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # B[i,j,k] = A[i,j,k] + laplacian
    addsd %xmm0, %xmm1
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd %xmm1, (%r15,%rax,8)
    
    inc %r10
    jmp .loop_k
    
.loop_j_next:
    inc %r9
    jmp .loop_j
    
.loop_i_next:
    inc %r8
    jmp .loop_i
    
.step_loop_next:
    # Second half: A = B + 0.125 * laplacian(B)
    
    mov $1, %r8        # i = 1
.loop_i2:
    cmp %r13, %r8
    jge .half_done
    sub $1, %r13
    cmp %r13, %r8
    add $1, %r13
    jge .half_done
    
    mov $1, %r9        # j = 1
.loop_j2:
    cmp %r13, %r9
    jge .loop_i2_next
    sub $1, %r13
    cmp %r13, %r9
    add $1, %r13
    jge .loop_i2_next
    
    mov $1, %r10       # k = 1
.loop_k2:
    cmp %r13, %r10
    jge .loop_j2_next
    sub $1, %r13
    cmp %r13, %r10
    add $1, %r13
    jge .loop_j2_next
    
    # Compute index
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    
    # Load B[i,j,k]
    movsd (%r15,%rax,8), %xmm0
    
    # Compute laplacian of B
    mov %r8, %rax
    sub $1, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15,%rax,8), %xmm1
    
    mov %r8, %rax
    add $1, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15,%rax,8), %xmm2
    
    addsd %xmm2, %xmm1
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm2, %xmm2
    subsd %xmm2, %xmm1
    
    # j-1 direction
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    sub $1, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15,%rax,8), %xmm3
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    add $1, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15,%rax,8), %xmm4
    
    addsd %xmm4, %xmm3
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15,%rax,8), %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm3
    addsd %xmm3, %xmm1
    
    # k-1 direction
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    sub $1, %rax
    movsd (%r15,%rax,8), %xmm3
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    add $1, %rax
    movsd (%r15,%rax,8), %xmm4
    
    addsd %xmm4, %xmm3
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd (%r15,%rax,8), %xmm4
    addsd %xmm4, %xmm4
    subsd %xmm4, %xmm3
    addsd %xmm3, %xmm1
    
    # Multiply by 0.125
    movsd .const_0125(%rip), %xmm2
    mulsd %xmm2, %xmm1
    
    # A[i,j,k] = B[i,j,k] + laplacian
    addsd %xmm0, %xmm1
    
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    movsd %xmm1, (%r14,%rax,8)
    
    inc %r10
    jmp .loop_k2
    
.loop_j2_next:
    inc %r9
    jmp .loop_j2
    
.loop_i2_next:
    inc %r8
    jmp .loop_i2
    
.half_done:
    inc %rbx
    jmp .step_loop
    
.done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.const_0125:
    .double 0.125
