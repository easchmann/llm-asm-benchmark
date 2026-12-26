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
    
    mov %rdi, %r12        # r12 = tsteps
    mov %rsi, %r13        # r13 = n
    mov %rdx, %r14        # r14 = A
    mov %rcx, %r15        # r15 = B
    
    test %r12, %r12
    jz .Ldone
    
.Ltimestep_loop:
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
    
    # index = (i*n + j)*n + k
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    
    # Center: A[i][j][k]
    movsd (%r14,%rax,8), %xmm0
    
    # A[i-1][j][k]: subtract n*n
    mov %r13, %rcx
    imul %r13, %rcx
    mov %rax, %rdx
    sub %rcx, %rdx
    movsd (%r14,%rdx,8), %xmm1
    
    # A[i+1][j][k]: add n*n
    mov %r13, %rcx
    imul %r13, %rcx
    mov %rax, %rdx
    add %rcx, %rdx
    movsd (%r14,%rdx,8), %xmm2
    
    # A[i][j-1][k]: subtract n
    mov %rax, %rdx
    sub %r13, %rdx
    movsd (%r14,%rdx,8), %xmm3
    
    # A[i][j+1][k]: add n
    mov %rax, %rdx
    add %r13, %rdx
    movsd (%r14,%rdx,8), %xmm4
    
    # A[i][j][k-1]: subtract 1
    mov %rax, %rdx
    sub $1, %rdx
    movsd (%r14,%rdx,8), %xmm5
    
    # A[i][j][k+1]: add 1
    mov %rax, %rdx
    add $1, %rdx
    movsd (%r14,%rdx,8), %xmm6
    
    # i-direction: A[i+1] - 2*A[i] + A[i-1]
    movsd %xmm2, %xmm7   # xmm7 = A[i+1]
    addsd %xmm1, %xmm7   # xmm7 += A[i-1]
    movsd %xmm0, %xmm8   # xmm8 = A[i]
    addsd %xmm8, %xmm8   # xmm8 = 2*A[i]
    subsd %xmm8, %xmm7   # xmm7 = A[i+1] + A[i-1] - 2*A[i]
    
    # j-direction: A[i][j+1] - 2*A[i] + A[i][j-1]
    movsd %xmm4, %xmm8   # xmm8 = A[j+1]
    addsd %xmm3, %xmm8   # xmm8 += A[j-1]
    movsd %xmm0, %xmm9   # xmm9 = A[i]
    addsd %xmm9, %xmm9   # xmm9 = 2*A[i]
    subsd %xmm9, %xmm8   # xmm8 = A[j+1] + A[j-1] - 2*A[i]
    
    # k-direction: A[i][j][k+1] - 2*A[i] + A[i][j][k-1]
    movsd %xmm6, %xmm9   # xmm9 = A[k+1]
    addsd %xmm5, %xmm9   # xmm9 += A[k-1]
    movsd %xmm0, %xmm10  # xmm10 = A[i]
    addsd %xmm10, %xmm10 # xmm10 = 2*A[i]
    subsd %xmm10, %xmm9  # xmm9 = A[k+1] + A[k-1] - 2*A[i]
    
    # Sum all three directions
    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7
    
    # Multiply by 0.125
    mulsd .Lconst_0125(%rip), %xmm7
    
    # Add center value
    addsd %xmm0, %xmm7
    
    # Store in B[i][j][k]
    movsd %xmm7, (%r15,%rax,8)
    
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
    
    # index = (i*n + j)*n + k
    mov %rbx, %rax
    imul %r13, %rax
    add %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    
    # Center: B[i][j][k]
    movsd (%r15,%rax,8), %xmm0
    
    # B[i-1][j][k]
    mov %r13, %rcx
    imul %r13, %rcx
    mov %rax, %rdx
    sub %rcx, %rdx
    movsd (%r15,%rdx,8), %xmm1
    
    # B[i+1][j][k]
    mov %r13, %rcx
    imul %r13, %rcx
    mov %rax, %rdx
    add %rcx, %rdx
    movsd (%r15,%rdx,8), %xmm2
    
    # B[i][j-1][k]
    mov %rax, %rdx
    sub %r13, %rdx
    movsd (%r15,%rdx,8), %xmm3
    
    # B[i][j+1][k]
    mov %rax, %rdx
    add %r13, %rdx
    movsd (%r15,%rdx,8), %xmm4
    
    # B[i][j][k-1]
    mov %rax, %rdx
    sub $1, %rdx
    movsd (%r15,%rdx,8), %xmm5
    
    # B[i][j][k+1]
    mov %rax, %rdx
    add $1, %rdx
    movsd (%r15,%rdx,8), %xmm6
    
    # i-direction
    movsd %xmm2, %xmm7
    addsd %xmm1, %xmm7
    movsd %xmm0, %xmm8
    addsd %xmm8, %xmm8
    subsd %xmm8, %xmm7
    
    # j-direction
    movsd %xmm4, %xmm8
    addsd %xmm3, %xmm8
    movsd %xmm0, %xmm9
    addsd %xmm9, %xmm9
    subsd %xmm9, %xmm8
    
    # k-direction
    movsd %xmm6, %xmm9
    addsd %xmm5, %xmm9
    movsd %xmm0, %xmm10
    addsd %xmm10, %xmm10
    subsd %xmm10, %xmm9
    
    # Sum
    addsd %xmm8, %xmm7
    addsd %xmm9, %xmm7
    
    # Multiply by 0.125
    mulsd .Lconst_0125(%rip), %xmm7
    
    # Add center
    addsd %xmm0, %xmm7
    
    # Store in A[i][j][k]
    movsd %xmm7, (%r14,%rax,8)
    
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
