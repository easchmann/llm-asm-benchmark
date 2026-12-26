# heat3d implementation in x86-64 assembly
# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

.globl heat3d
.type heat3d, @function
heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    
    test %r12, %r12
    jz .Ldone
    
.Ltimestep_loop:
    # Forward pass: compute B from A
    mov $1, %rbx          # i = 1
    
.Lloop_i_forward:
    cmp %r13, %rbx
    jge .Lforward_done
    
    mov $1, %r8           # j = 1
    
.Lloop_j_forward:
    cmp %r13, %r8
    jge .Lnext_i_forward
    
    mov $1, %r9           # k = 1
    
.Lloop_k_forward:
    cmp %r13, %r9
    jge .Lnext_j_forward
    
    # Compute indices
    # index = (i*n + j)*n + k
    mov %rbx, %rax
    imul %r13, %rax       # rax = i*n
    add %r8, %rax         # rax = i*n + j
    imul %r13, %rax       # rax = (i*n + j)*n
    add %r9, %rax         # rax = (i*n + j)*n + k
    
    # Load A[i][j][k]
    movsd (%r14,%rax,8), %xmm0
    
    # Compute neighbors offsets
    # For i direction: i+1, i-1
    mov %r13, %r10
    neg %r10
    # A[i-1][j][k] is at offset -n*n*8 from A[i][j][k]
    movsd (%r14,%rax,8), %xmm1
    mov %rbx, %rcx
    dec %rcx
    imul %r13, %rcx
    add %r8, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    movsd (%r14,%rcx,8), %xmm2  # A[i-1][j][k]
    
    mov %rbx, %rcx
    inc %rcx
    imul %r13, %rcx
    add %r8, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    movsd (%r14,%rcx,8), %xmm3  # A[i+1][j][k]
    
    # j direction: j+1, j-1
    mov %r8, %rcx
    dec %rcx
    mov %rbx, %r10
    imul %r13, %r10
    add %rcx, %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r14,%r10,8), %xmm4  # A[i][j-1][k]
    
    mov %r8, %rcx
    inc %rcx
    mov %rbx, %r10
    imul %r13, %r10
    add %rcx, %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r14,%r10,8), %xmm5  # A[i][j+1][k]
    
    # k direction: k+1, k-1
    mov %r9, %rcx
    dec %rcx
    mov %rbx, %r10
    imul %r13, %r10
    add %r8, %r10
    imul %r13, %r10
    add %rcx, %r10
    movsd (%r14,%r10,8), %xmm6  # A[i][j][k-1]
    
    mov %r9, %rcx
    inc %rcx
    mov %rbx, %r10
    imul %r13, %r10
    add %r8, %r10
    imul %r13, %r10
    add %rcx, %r10
    movsd (%r14,%r10,8), %xmm7  # A[i][j][k+1]
    
    # Compute the stencil
    # result = A[i][j][k] + 0.125 * (...)
    # = A[i][j][k] + 0.125 * ((A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k]) + ...)
    
    movsd .Lconst_0125(%rip), %xmm8
    
    # i direction contribution
    movsd %xmm3, %xmm9           # xmm9 = A[i+1]
    subsd %xmm1, %xmm9           # xmm9 -= A[i]
    movsd %xmm1, %xmm10
    addsd %xmm10, %xmm10         # xmm10 = 2*A[i]
    subsd %xmm10, %xmm9          # xmm9 = A[i+1] - 2*A[i]
    addsd %xmm2, %xmm9           # xmm9 = A[i+1] - 2*A[i] + A[i-1]
    
    # j direction contribution
    movsd %xmm5, %xmm10          # xmm10 = A[j+1]
    subsd %xmm1, %xmm10          # xmm10 -= A[i]
    movsd %xmm1, %xmm11
    addsd %xmm11, %xmm11         # xmm11 = 2*A[i]
    subsd %xmm11, %xmm10         # xmm10 = A[j+1] - 2*A[i]
    addsd %xmm4, %xmm10          # xmm10 = A[j+1] - 2*A[i] + A[j-1]
    
    # k direction contribution
    movsd %xmm7, %xmm11          # xmm11 = A[k+1]
    subsd %xmm1, %xmm11          # xmm11 -= A[i]
    movsd %xmm1, %xmm12
    addsd %xmm12, %xmm12         # xmm12 = 2*A[i]
    subsd %xmm12, %xmm11         # xmm11 = A[k+1] - 2*A[i]
    addsd %xmm6, %xmm11          # xmm11 = A[k+1] - 2*A[i] + A[k-1]
    
    # Sum contributions
    addsd %xmm10, %xmm9
    addsd %xmm11, %xmm9
    
    # Multiply by 0.125
    mulsd %xmm8, %xmm9
    
    # Add to A[i][j][k]
    addsd %xmm0, %xmm9
    
    # Store in B[i][j][k]
    movsd %xmm9, (%r15,%rax,8)
    
    inc %r9
    jmp .Lloop_k_forward
    
.Lnext_j_forward:
    inc %r8
    jmp .Lloop_j_forward
    
.Lnext_i_forward:
    inc %rbx
    jmp .Lloop_i_forward
    
.Lforward_done:
    # Backward pass: compute A from B
    mov $1, %rbx
    
.Lloop_i_backward:
    cmp %r13, %rbx
    jge .Lbackward_done
    
    mov $1, %r8
    
.Lloop_j_backward:
    cmp %r13, %r8
    jge .Lnext_i_backward
    
    mov $1, %r9
    
.Lloop_k_backward:
    cmp %r13, %r9
    jge .Lnext_j_backward
    
    # Compute indices
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    
    # Load B[i][j][k]
    movsd (%r15,%rax,8), %xmm0
    
    # Load neighbors from B
    mov %rbx, %rcx
    dec %rcx
    imul %r13, %rcx
    add %r8, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    movsd (%r15,%rcx,8), %xmm2  # B[i-1][j][k]
    
    mov %rbx, %rcx
    inc %rcx
    imul %r13, %rcx
    add %r8, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    movsd (%r15,%rcx,8), %xmm3  # B[i+1][j][k]
    
    mov %r8, %rcx
    dec %rcx
    mov %rbx, %r10
    imul %r13, %r10
    add %rcx, %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r15,%r10,8), %xmm4  # B[i][j-1][k]
    
    mov %r8, %rcx
    inc %rcx
    mov %rbx, %r10
    imul %r13, %r10
    add %rcx, %r10
    imul %r13, %r10
    add %r9, %r10
    movsd (%r15,%r10,8), %xmm5  # B[i][j+1][k]
    
    mov %r9, %rcx
    dec %rcx
    mov %rbx, %r10
    imul %r13, %r10
    add %r8, %r10
    imul %r13, %r10
    add %rcx, %r10
    movsd (%r15,%r10,8), %xmm6  # B[i][j][k-1]
    
    mov %r9, %rcx
    inc %rcx
    mov %rbx, %r10
    imul %r13, %r10
    add %r8, %r10
    imul %r13, %r10
    add %rcx, %r10
    movsd (%r15,%r10,8), %xmm7  # B[i][j][k+1]
    
    movsd .Lconst_0125(%rip), %xmm8
    
    # i direction
    movsd %xmm3, %xmm9
    subsd %xmm0, %xmm9
    movsd %xmm0, %xmm10
    addsd %xmm10, %xmm10
    subsd %xmm10, %xmm9
    addsd %xmm2, %xmm9
    
    # j direction
    movsd %xmm5, %xmm10
    subsd %xmm0, %xmm10
    movsd %xmm0, %xmm11
    addsd %xmm11, %xmm11
    subsd %xmm11, %xmm10
    addsd %xmm4, %xmm10
    
    # k direction
    movsd %xmm7, %xmm11
    subsd %xmm0, %xmm11
    movsd %xmm0, %xmm12
    addsd %xmm12, %xmm12
    subsd %xmm12, %xmm11
    addsd %xmm6, %xmm11
    
    addsd %xmm10, %xmm9
    addsd %xmm11, %xmm9
    
    mulsd %xmm8, %xmm9
    addsd %xmm0, %xmm9
    
    # Store in A[i][j][k]
    movsd %xmm9, (%r14,%rax,8)
    
    inc %r9
    jmp .Lloop_k_backward
    
.Lnext_j_backward:
    inc %r8
    jmp .Lloop_j_backward
    
.Lnext_i_backward:
    inc %rbx
    jmp .Lloop_i_backward
    
.Lbackward_done:
    dec %r12
    jnz .Ltimestep_loop
    
.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.Lconst_0125:
    .double 0.125
