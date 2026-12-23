.globl heat3d
.text

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B

heat3d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    cmp     $0, %rdi
    jle     .heat3d_exit
    
    mov     %rsi, %r12        # r12 = n
    mov     %rdx, %r13        # r13 = A
    mov     %rcx, %r14        # r14 = B
    mov     $0, %r15          # r15 = t
    
    mov     %rsi, %rax
    imul    %rsi, %rax
    mov     %rax, %rbx        # rbx = n*n (stride for i dimension)
    
.heat3d_time_loop:
    cmp     %r15, %rdi
    jle     .heat3d_exit
    
    # First phase: compute B from A
    mov     $1, %r8           # i = 1
.heat3d_phase1_i_loop:
    cmp     %r12, %r8
    jge     .heat3d_phase1_done
    
    mov     $1, %r9           # j = 1
.heat3d_phase1_j_loop:
    cmp     %r12, %r9
    jge     .heat3d_phase1_i_next
    
    mov     $1, %r10          # k = 1
.heat3d_phase1_k_loop:
    cmp     %r12, %r10
    jge     .heat3d_phase1_j_next
    
    # Compute index for A[i,j,k]
    mov     %r8, %rax
    imul    %r12, %rax
    add     %r9, %rax
    imul    %r12, %rax
    add     %r10, %rax
    
    # Load A[i,j,k]
    movsd   (%r13,%rax,8), %xmm0
    
    # Load A[i+1,j,k]
    mov     %rax, %r11
    add     %rbx, %r11
    movsd   (%r13,%r11,8), %xmm1
    
    # Load A[i-1,j,k]
    mov     %rax, %r11
    sub     %rbx, %r11
    movsd   (%r13,%r11,8), %xmm2
    
    # Load A[i,j+1,k]
    mov     %rax, %r11
    add     %r12, %r11
    movsd   (%r13,%r11,8), %xmm3
    
    # Load A[i,j-1,k]
    mov     %rax, %r11
    sub     %r12, %r11
    movsd   (%r13,%r11,8), %xmm4
    
    # Load A[i,j,k+1]
    mov     %rax, %r11
    add     $1, %r11
    movsd   (%r13,%r11,8), %xmm5
    
    # Load A[i,j,k-1]
    mov     %rax, %r11
    sub     $1, %r11
    movsd   (%r13,%r11,8), %xmm6
    
    # Compute first term: 0.125 * (A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k])
    movsd   %xmm1, %xmm7
    subsd   %xmm0, %xmm7
    subsd   %xmm0, %xmm7
    addsd   %xmm2, %xmm7
    mulsd   .LC0, %xmm7      # multiply by 0.125
    
    # Compute second term: 0.125 * (A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k])
    movsd   %xmm3, %xmm8
    subsd   %xmm0, %xmm8
    subsd   %xmm0, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   .LC0, %xmm8      # multiply by 0.125
    
    # Compute third term: 0.125 * (A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1])
    movsd   %xmm5, %xmm9
    subsd   %xmm0, %xmm9
    subsd   %xmm0, %xmm9
    addsd   %xmm6, %xmm9
    mulsd   .LC0, %xmm9      # multiply by 0.125
    
    # Sum all terms and add A[i,j,k]
    addsd   %xmm8, %xmm7
    addsd   %xmm9, %xmm7
    addsd   %xmm0, %xmm7
    
    # Store in B[i,j,k]
    movsd   %xmm7, (%r14,%rax,8)
    
    inc     %r10
    jmp     .heat3d_phase1_k_loop
    
.heat3d_phase1_j_next:
    inc     %r9
    jmp     .heat3d_phase1_j_loop
    
.heat3d_phase1_i_next:
    inc     %r8
    jmp     .heat3d_phase1_i_loop
    
.heat3d_phase1_done:
    # Second phase: compute A from B
    mov     $1, %r8           # i = 1
.heat3d_phase2_i_loop:
    cmp     %r12, %r8
    jge     .heat3d_phase2_done
    
    mov     $1, %r9           # j = 1
.heat3d_phase2_j_loop:
    cmp     %r12, %r9
    jge     .heat3d_phase2_i_next
    
    mov     $1, %r10          # k = 1
.heat3d_phase2_k_loop:
    cmp     %r12, %r10
    jge     .heat3d_phase2_j_next
    
    # Compute index for B[i,j,k]
    mov     %r8, %rax
    imul    %r12, %rax
    add     %r9, %rax
    imul    %r12, %rax
    add     %r10, %rax
    
    # Load B[i,j,k]
    movsd   (%r14,%rax,8), %xmm0
    
    # Load B[i+1,j,k]
    mov     %rax, %r11
    add     %rbx, %r11
    movsd   (%r14,%r11,8), %xmm1
    
    # Load B[i-1,j,k]
    mov     %rax, %r11
    sub     %rbx, %r11
    movsd   (%r14,%r11,8), %xmm2
    
    # Load B[i,j+1,k]
    mov     %rax, %r11
    add     %r12, %r11
    movsd   (%r14,%r11,8), %xmm3
    
    # Load B[i,j-1,k]
    mov     %rax, %r11
    sub     %r12, %r11
    movsd   (%r14,%r11,8), %xmm4
    
    # Load B[i,j,k+1]
    mov     %rax, %r11
    add     $1, %r11
    movsd   (%r14,%r11,8), %xmm5
    
    # Load B[i,j,k-1]
    mov     %rax, %r11
    sub     $1, %r11
    movsd   (%r14,%r11,8), %xmm6
    
    # Compute first term: 0.125 * (B[i+1,j,k] - 2*B[i,j,k] + B[i-1,j,k])
    movsd   %xmm1, %xmm7
    subsd   %xmm0, %xmm7
    subsd   %xmm0, %xmm7
    addsd   %xmm2, %xmm7
    mulsd   .LC0, %xmm7      # multiply by 0.125
    
    # Compute second term: 0.125 * (B[i,j+1,k] - 2*B[i,j,k] + B[i,j-1,k])
    movsd   %xmm3, %xmm8
    subsd   %xmm0, %xmm8
    subsd   %xmm0, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   .LC0, %xmm8      # multiply by 0.125
    
    # Compute third term: 0.125 * (B[i,j,k+1] - 2*B[i,j,k] + B[i,j,k-1])
    movsd   %xmm5, %xmm9
    subsd   %xmm0, %xmm9
    subsd   %xmm0, %xmm9
    addsd   %xmm6, %xmm9
    mulsd   .LC0, %xmm9      # multiply by 0.125
    
    # Sum all terms and add B[i,j,k]
    addsd   %xmm8, %xmm7
    addsd   %xmm9, %xmm7
    addsd   %xmm0, %xmm7
    
    # Store in A[i,j,k]
    movsd   %xmm7, (%r13,%rax,8)
    
    inc     %r10
    jmp     .heat3d_phase2_k_loop
    
.heat3d_phase2_j_next:
    inc     %r9
    jmp     .heat3d_phase2_j_loop
    
.heat3d_phase2_i_next:
    inc     %r8
    jmp     .heat3d_phase2_i_loop
    
.heat3d_phase2_done:
    inc     %r15
    jmp     .heat3d_time_loop
    
.heat3d_exit:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.data
.LC0:
    .double 0.125
