.globl heat3d

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B

heat3d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Save arguments
    mov     %rdi, %r12          # r12 = tsteps
    mov     %rsi, %r13          # r13 = n
    mov     %rdx, %r14          # r14 = A
    mov     %rcx, %r15          # r15 = B
    
    # Check if tsteps <= 0
    test    %r12, %r12
    jle     .heat3d_done
    
    # Check if n < 3
    cmp     $3, %r13
    jl      .heat3d_done
    
    # Precompute n^2 for indexing
    mov     %r13, %rax
    imul    %r13, %rax          # rax = n*n
    mov     %rax, %rbx          # rbx = n*n
    
.heat3d_loop_tsteps:
    # First half: compute B from A
    call    .compute_step_A_to_B
    
    # Second half: compute A from B
    call    .compute_step_B_to_A
    
    dec     %r12
    jnz     .heat3d_loop_tsteps
    
.heat3d_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.compute_step_A_to_B:
    # Compute B from A
    # B[i,j,k] = A[i,j,k] + 0.125 * (D_i + D_j + D_k) A
    push    %rbp
    mov     %rsp, %rbp
    sub     $16, %rsp
    
    # Loop over interior points: 1 <= i,j,k <= n-2
    mov     $1, %r8             # i = 1
    
.loop_i_A_to_B:
    cmp     %r13, %r8
    jge     .end_i_A_to_B
    
    mov     $1, %r9             # j = 1
    
.loop_j_A_to_B:
    cmp     %r13, %r9
    jge     .end_j_A_to_B
    
    mov     $1, %r10            # k = 1
    
.loop_k_A_to_B:
    cmp     %r13, %r10
    jge     .end_k_A_to_B
    
    # Compute index for (i,j,k): (i*n + j)*n + k
    mov     %r8, %rax
    imul    %r13, %rax
    add     %r9, %rax
    imul    %r13, %rax
    add     %r10, %rax
    
    # Load A[i,j,k]
    movsd   (%r14,%rax,8), %xmm0
    
    # Compute D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    mov     %r8, %rcx
    inc     %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r14,%rcx,8), %xmm1    # A[i+1,j,k]
    
    mov     %r8, %rcx
    dec     %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r14,%rcx,8), %xmm2    # A[i-1,j,k]
    
    addsd   %xmm2, %xmm1
    mov     $2, %ecx
    cvtsi2sd %ecx, %xmm3
    mulsd   %xmm0, %xmm3
    subsd   %xmm3, %xmm1            # D_i in xmm1
    
    # Compute D_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    mov     %r8, %rcx
    imul    %r13, %rcx
    mov     %r9, %rdx
    inc     %rdx
    add     %rdx, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r14,%rcx,8), %xmm2    # A[i,j+1,k]
    
    mov     %r8, %rcx
    imul    %r13, %rcx
    mov     %r9, %rdx
    dec     %rdx
    add     %rdx, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r14,%rcx,8), %xmm3    # A[i,j-1,k]
    
    addsd   %xmm3, %xmm2
    mov     $2, %ecx
    cvtsi2sd %ecx, %xmm3
    mulsd   %xmm0, %xmm3
    subsd   %xmm3, %xmm2            # D_j in xmm2
    
    # Compute D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    mov     %r8, %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    mov     %r10, %rdx
    inc     %rdx
    add     %rdx, %rcx
    movsd   (%r14,%rcx,8), %xmm3    # A[i,j,k+1]
    
    mov     %r8, %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    mov     %r10, %rdx
    dec     %rdx
    add     %rdx, %rcx
    movsd   (%r14,%rcx,8), %xmm4    # A[i,j,k-1]
    
    addsd   %xmm4, %xmm3
    mov     $2, %ecx
    cvtsi2sd %ecx, %xmm4
    mulsd   %xmm0, %xmm4
    subsd   %xmm4, %xmm3            # D_k in xmm3
    
    # Add all D's: xmm1 + xmm2 + xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    
    # Multiply by 0.125
    movsd   .factor(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    
    # Add to A[i,j,k]
    addsd   %xmm0, %xmm1
    
    # Store in B[i,j,k]
    mov     %r8, %rax
    imul    %r13, %rax
    add     %r9, %rax
    imul    %r13, %rax
    add     %r10, %rax
    movsd   %xmm1, (%r15,%rax,8)
    
    inc     %r10
    jmp     .loop_k_A_to_B
    
.end_k_A_to_B:
    inc     %r9
    jmp     .loop_j_A_to_B
    
.end_j_A_to_B:
    inc     %r8
    jmp     .loop_i_A_to_B
    
.end_i_A_to_B:
    mov     %rbp, %rsp
    pop     %rbp
    ret

.compute_step_B_to_A:
    # Compute A from B
    push    %rbp
    mov     %rsp, %rbp
    sub     $16, %rsp
    
    # Loop over interior points: 1 <= i,j,k <= n-2
    mov     $1, %r8             # i = 1
    
.loop_i_B_to_A:
    cmp     %r13, %r8
    jge     .end_i_B_to_A
    
    mov     $1, %r9             # j = 1
    
.loop_j_B_to_A:
    cmp     %r13, %r9
    jge     .end_j_B_to_A
    
    mov     $1, %r10            # k = 1
    
.loop_k_B_to_A:
    cmp     %r13, %r10
    jge     .end_k_B_to_A
    
    # Compute index for (i,j,k): (i*n + j)*n + k
    mov     %r8, %rax
    imul    %r13, %rax
    add     %r9, %rax
    imul    %r13, %rax
    add     %r10, %rax
    
    # Load B[i,j,k]
    movsd   (%r15,%rax,8), %xmm0
    
    # Compute D_i = B[i+1,j,k] - 2*B[i,j,k] + B[i-1,j,k]
    mov     %r8, %rcx
    inc     %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r15,%rcx,8), %xmm1    # B[i+1,j,k]
    
    mov     %r8, %rcx
    dec     %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r15,%rcx,8), %xmm2    # B[i-1,j,k]
    
    addsd   %xmm2, %xmm1
    mov     $2, %ecx
    cvtsi2sd %ecx, %xmm3
    mulsd   %xmm0, %xmm3
    subsd   %xmm3, %xmm1            # D_i in xmm1
    
    # Compute D_j = B[i,j+1,k] - 2*B[i,j,k] + B[i,j-1,k]
    mov     %r8, %rcx
    imul    %r13, %rcx
    mov     %r9, %rdx
    inc     %rdx
    add     %rdx, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r15,%rcx,8), %xmm2    # B[i,j+1,k]
    
    mov     %r8, %rcx
    imul    %r13, %rcx
    mov     %r9, %rdx
    dec     %rdx
    add     %rdx, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r15,%rcx,8), %xmm3    # B[i,j-1,k]
    
    addsd   %xmm3, %xmm2
    mov     $2, %ecx
    cvtsi2sd %ecx, %xmm3
    mulsd   %xmm0, %xmm3
    subsd   %xmm3, %xmm2            # D_j in xmm2
    
    # Compute D_k = B[i,j,k+1] - 2*B[i,j,k] + B[i,j,k-1]
    mov     %r8, %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    mov     %r10, %rdx
    inc     %rdx
    add     %rdx, %rcx
    movsd   (%r15,%rcx,8), %xmm3    # B[i,j,k+1]
    
    mov     %r8, %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    mov     %r10, %rdx
    dec     %rdx
    add     %rdx, %rcx
    movsd   (%r15,%rcx,8), %xmm4    # B[i,j,k-1]
    
    addsd   %xmm4, %xmm3
    mov     $2, %ecx
    cvtsi2sd %ecx, %xmm4
    mulsd   %xmm0, %xmm4
    subsd   %xmm4, %xmm3            # D_k in xmm3
    
    # Add all D's: xmm1 + xmm2 + xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    
    # Multiply by 0.125
    movsd   .factor(%rip), %xmm2
    mulsd   %xmm2, %xmm1
    
    # Add to B[i,j,k]
    addsd   %xmm0, %xmm1
    
    # Store in A[i,j,k]
    mov     %r8, %rax
    imul    %r13, %rax
    add     %r9, %rax
    imul    %r13, %rax
    add     %r10, %rax
    movsd   %xmm1, (%r14,%rax,8)
    
    inc     %r10
    jmp     .loop_k_B_to_A
    
.end_k_B_to_A:
    inc     %r9
    jmp     .loop_j_B_to_A
    
.end_j_B_to_A:
    inc     %r8
    jmp     .loop_i_B_to_A
    
.end_i_B_to_A:
    mov     %rbp, %rsp
    pop     %rbp
    ret

.data
.factor:
    .double 0.125
