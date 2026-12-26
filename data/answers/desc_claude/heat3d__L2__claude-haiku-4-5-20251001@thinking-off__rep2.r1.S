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
    sub     $8, %rsp
    
    mov     %rdi, %r12          # r12 = tsteps
    mov     %rsi, %r13          # r13 = n
    mov     %rdx, %r14          # r14 = A
    mov     %rcx, %r15          # r15 = B
    
    test    %r12, %r12
    jle     .heat3d_done
    
    cmp     $3, %r13
    jl      .heat3d_done
    
    movsd   .factor(%rip), %xmm7  # preload 0.125
    
.heat3d_loop_tsteps:
    # First half: compute B from A
    mov     $1, %r8             # i = 1
    
.loop_i_A_to_B:
    mov     %r13, %rax
    dec     %rax                # rax = n-1
    cmp     %rax, %r8
    jge     .end_i_A_to_B
    
    mov     $1, %r9             # j = 1
    
.loop_j_A_to_B:
    cmp     %rax, %r9
    jge     .end_j_A_to_B
    
    mov     $1, %r10            # k = 1
    
.loop_k_A_to_B:
    cmp     %rax, %r10
    jge     .end_k_A_to_B
    
    # Calculate base index for (i,j,k)
    # index = (i*n + j)*n + k = i*n^2 + j*n + k
    mov     %r8, %rbx
    imul    %r13, %rbx          # rbx = i*n
    add     %r9, %rbx           # rbx = i*n + j
    imul    %r13, %rbx          # rbx = (i*n + j)*n
    add     %r10, %rbx          # rbx = (i*n + j)*n + k
    
    # Load A[i,j,k]
    movsd   (%r14,%rbx,8), %xmm0
    
    # Compute D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
    mov     %r8, %rcx
    inc     %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r14,%rcx,8), %xmm1
    
    mov     %r8, %rcx
    dec     %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r14,%rcx,8), %xmm2
    
    addsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm0        # xmm0 = A[i,j,k]^2, reuse for 2*A[i,j,k]
    mov     $2, %ecx
    cvtsi2sd %ecx, %xmm3
    movsd   (%r14,%rbx,8), %xmm0  # reload A[i,j,k]
    mulsd   %xmm3, %xmm0        # xmm0 = 2*A[i,j,k]
    subsd   %xmm0, %xmm1        # D_i in xmm1
    
    # Compute D_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
    mov     %r8, %rcx
    imul    %r13, %rcx
    mov     %r9, %rdx
    inc     %rdx
    add     %rdx, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r14,%rcx,8), %xmm2
    
    mov     %r8, %rcx
    imul    %r13, %rcx
    mov     %r9, %rdx
    dec     %rdx
    add     %rdx, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r14,%rcx,8), %xmm3
    
    addsd   %xmm3, %xmm2
    movsd   (%r14,%rbx,8), %xmm0
    mov     $2, %ecx
    cvtsi2sd %ecx, %xmm3
    mulsd   %xmm3, %xmm0
    subsd   %xmm0, %xmm2        # D_j in xmm2
    
    # Compute D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
    mov     %r8, %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    mov     %r10, %rdx
    inc     %rdx
    add     %rdx, %rcx
    movsd   (%r14,%rcx,8), %xmm3
    
    mov     %r8, %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    mov     %r10, %rdx
    dec     %rdx
    add     %rdx, %rcx
    movsd   (%r14,%rcx,8), %xmm4
    
    addsd   %xmm4, %xmm3
    movsd   (%r14,%rbx,8), %xmm0
    mov     $2, %ecx
    cvtsi2sd %ecx, %xmm4
    mulsd   %xmm4, %xmm0
    subsd   %xmm0, %xmm3        # D_k in xmm3
    
    # Add all D's: xmm1 + xmm2 + xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    
    # Multiply by 0.125
    mulsd   %xmm7, %xmm1
    
    # Add to A[i,j,k]
    movsd   (%r14,%rbx,8), %xmm0
    addsd   %xmm0, %xmm1
    
    # Store in B[i,j,k]
    movsd   %xmm1, (%r15,%rbx,8)
    
    inc     %r10
    jmp     .loop_k_A_to_B
    
.end_k_A_to_B:
    inc     %r9
    jmp     .loop_j_A_to_B
    
.end_j_A_to_B:
    inc     %r8
    jmp     .loop_i_A_to_B
    
.end_i_A_to_B:
    # Second half: compute A from B
    mov     $1, %r8             # i = 1
    mov     %r13, %rax
    dec     %rax                # rax = n-1
    
.loop_i_B_to_A:
    cmp     %rax, %r8
    jge     .heat3d_loop_end
    
    mov     $1, %r9             # j = 1
    
.loop_j_B_to_A:
    cmp     %rax, %r9
    jge     .end_j_B_to_A
    
    mov     $1, %r10            # k = 1
    
.loop_k_B_to_A:
    cmp     %rax, %r10
    jge     .end_k_B_to_A
    
    # Calculate base index for (i,j,k)
    mov     %r8, %rbx
    imul    %r13, %rbx
    add     %r9, %rbx
    imul    %r13, %rbx
    add     %r10, %rbx
    
    # Load B[i,j,k]
    movsd   (%r15,%rbx,8), %xmm0
    
    # Compute D_i = B[i+1,j,k] - 2*B[i,j,k] + B[i-1,j,k]
    mov     %r8, %rcx
    inc     %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r15,%rcx,8), %xmm1
    
    mov     %r8, %rcx
    dec     %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r15,%rcx,8), %xmm2
    
    addsd   %xmm2, %xmm1
    movsd   (%r15,%rbx,8), %xmm0
    mov     $2, %ecx
    cvtsi2sd %ecx, %xmm3
    mulsd   %xmm3, %xmm0
    subsd   %xmm0, %xmm1        # D_i in xmm1
    
    # Compute D_j = B[i,j+1,k] - 2*B[i,j,k] + B[i,j-1,k]
    mov     %r8, %rcx
    imul    %r13, %rcx
    mov     %r9, %rdx
    inc     %rdx
    add     %rdx, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r15,%rcx,8), %xmm2
    
    mov     %r8, %rcx
    imul    %r13, %rcx
    mov     %r9, %rdx
    dec     %rdx
    add     %rdx, %rcx
    imul    %r13, %rcx
    add     %r10, %rcx
    movsd   (%r15,%rcx,8), %xmm3
    
    addsd   %xmm3, %xmm2
    movsd   (%r15,%rbx,8), %xmm0
    mov     $2, %ecx
    cvtsi2sd %ecx, %xmm3
    mulsd   %xmm3, %xmm0
    subsd   %xmm0, %xmm2        # D_j in xmm2
    
    # Compute D_k = B[i,j,k+1] - 2*B[i,j,k] + B[i,j,k-1]
    mov     %r8, %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    mov     %r10, %rdx
    inc     %rdx
    add     %rdx, %rcx
    movsd   (%r15,%rcx,8), %xmm3
    
    mov     %r8, %rcx
    imul    %r13, %rcx
    add     %r9, %rcx
    imul    %r13, %rcx
    mov     %r10, %rdx
    dec     %rdx
    add     %rdx, %rcx
    movsd   (%r15,%rcx,8), %xmm4
    
    addsd   %xmm4, %xmm3
    movsd   (%r15,%rbx,8), %xmm0
    mov     $2, %ecx
    cvtsi2sd %ecx, %xmm4
    mulsd   %xmm4, %xmm0
    subsd   %xmm0, %xmm3        # D_k in xmm3
    
    # Add all D's: xmm1 + xmm2 + xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    
    # Multiply by 0.125
    mulsd   %xmm7, %xmm1
    
    # Add to B[i,j,k]
    movsd   (%r15,%rbx,8), %xmm0
    addsd   %xmm0, %xmm1
    
    # Store in A[i,j,k]
    movsd   %xmm1, (%r14,%rbx,8)
    
    inc     %r10
    jmp     .loop_k_B_to_A
    
.end_k_B_to_A:
    inc     %r9
    jmp     .loop_j_B_to_A
    
.end_j_B_to_A:
    inc     %r8
    jmp     .loop_i_B_to_A
    
.heat3d_loop_end:
    dec     %r12
    jnz     .heat3d_loop_tsteps
    
.heat3d_done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.data
.factor:
    .double 0.125
