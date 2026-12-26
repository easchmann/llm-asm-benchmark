    .text
    .globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    
    # r8 = n-2 (last index to write)
    lea -2(%rsi), %r8
    
    # r9 = n-9 (last starting index for vector loop that processes 8 doubles)
    # Need: i+8 <= n-2, so i <= n-10, i.e., i <= n-9 for the loop condition
    lea -9(%rsi), %r9
    
    vbroadcastsd .L_third(%rip), %ymm15
    
    xor %r10, %r10  # t counter
    
.L_time_loop:
    # --- Update B from A ---
    mov $1, %r12    # i = 1
    
    # Vector loop while i <= n-9
    cmp %r9, %r12
    jg .L_B_scalar_loop
.L_B_vector_loop:
    vmovupd -8(%rdx, %r12, 8), %ymm0      # A[i-1] .. A[i+6]
    vmovupd (%rdx, %r12, 8), %ymm1        # A[i] .. A[i+7]
    vmovupd 8(%rdx, %r12, 8), %ymm2       # A[i+1] .. A[i+8]
    
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    
    vmovupd %ymm0, (%rcx, %r12, 8)
    
    add $8, %r12
    cmp %r9, %r12
    jle .L_B_vector_loop
    
.L_B_scalar_loop:
    # Scalar remainder for B
    cmp %r8, %r12
    jg .L_B_done
.L_B_scalar:
    mov %r12, %r13
    movsd -8(%rdx, %r13, 8), %xmm0
    movsd (%rdx, %r13, 8), %xmm1
    movsd 8(%rdx, %r13, 8), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd .L_third(%rip), %xmm0
    movsd %xmm0, (%rcx, %r13, 8)
    inc %r12
    cmp %r8, %r12
    jle .L_B_scalar
.L_B_done:

    # --- Update A from B ---
    mov $1, %r12    # i = 1
    
    # Vector loop while i <= n-9
    cmp %r9, %r12
    jg .L_A_scalar_loop
.L_A_vector_loop:
    vmovupd -8(%rcx, %r12, 8), %ymm0      # B[i-1] .. B[i+6]
    vmovupd (%rcx, %r12, 8), %ymm1        # B[i] .. B[i+7]
    vmovupd 8(%rcx, %r12, 8), %ymm2       # B[i+1] .. B[i+8]
    
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    
    vmovupd %ymm0, (%rdx, %r12, 8)
    
    add $8, %r12
    cmp %r9, %r12
    jle .L_A_vector_loop
    
.L_A_scalar_loop:
    # Scalar remainder for A
    cmp %r8, %r12
    jg .L_A_done
.L_A_scalar:
    mov %r12, %r13
    movsd -8(%rcx, %r13, 8), %xmm0
    movsd (%rcx, %r13, 8), %xmm1
    movsd 8(%rcx, %r13, 8), %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    mulsd .L_third(%rip), %xmm0
    movsd %xmm0, (%rdx, %r13, 8)
    inc %r12
    cmp %r8, %r12
    jle .L_A_scalar
.L_A_done:

    inc %r10
    cmp %rdi, %r10
    jl .L_time_loop

    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .section .rodata
    .align 8
.L_third:
    .double 0.33333333333333333333
