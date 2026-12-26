    .text
    .globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp
    
    mov     %rdi, %r14           # n
    mov     %rsi, %r15           # m
    mov     %rdx, %r12           # C
    mov     %rcx, %r13           # A
    
    # Precompute some constants
    vzeroupper
    
    mov     %r15, %rax
    shl     $3, %rax             # m * 8
    mov     %rax, 8(%rsp)        # store A row stride bytes
    
    # For beta = 1 case, we still need to handle generally.
    # We will just load beta and use it each time.
    vmovsd  %xmm1, -8(%rbp)      # store beta
    
    # Outer loop over i = 0 .. n-1
    xor     %r8, %r8             # i = 0
.Li_loop:
    cmp     %r14, %r8
    jge     .Ldone
    
    # Inner loop over j = 0 .. i
    xor     %r9, %r9             # j = 0
.Lj_loop:
    cmp     %r8, %r9
    jg      .Lj_done
    
    # Compute C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
    # Address of C[i][j] = C + (i*n + j)*8
    mov     %r8, %rax
    imul    %r14, %rax
    add     %r9, %rax
    shl     $3, %rax
    add     %r12, %rax
    mov     %rax, %rbx           # rbx = &C[i][j]
    
    # Load old C value
    vmovsd  (%rbx), %xmm2        # xmm2 = C[i][j]
    vmovsd  -8(%rbp), %xmm3      # xmm3 = beta
    vmulsd  %xmm2, %xmm3, %xmm2  # xmm2 = beta * C[i][j]
    
    # Initialize dot product accumulator
    vxorpd  %xmm4, %xmm4, %xmm4  # xmm4 = sum = 0.0
    
    # Loop over k = 0 .. m-1
    xor     %r10, %r10           # k = 0
.Lk_loop:
    cmp     %r15, %r10
    jge     .Lk_done
    
    # A[i][k] address: A + (i*m + k)*8
    mov     %r8, %rax
    imul    %r15, %rax
    add     %r10, %rax
    shl     $3, %rax
    add     %r13, %rax
    vmovsd  (%rax), %xmm5        # xmm5 = A[i][k]
    
    # A[j][k] address: A + (j*m + k)*8
    mov     %r9, %rax
    imul    %r15, %rax
    add     %r10, %rax
    shl     $3, %rax
    add     %r13, %rax
    vmovsd  (%rax), %xmm6        # xmm6 = A[j][k]
    
    vmulsd  %xmm5, %xmm6, %xmm7  # xmm7 = A[i][k]*A[j][k]
    vaddsd  %xmm7, %xmm4, %xmm4  # sum += ...
    
    inc     %r10
    jmp     .Lk_loop
    
.Lk_done:
    # Add alpha * sum
    vmulsd  %xmm0, %xmm4, %xmm4  # xmm4 = alpha * sum
    vaddsd  %xmm4, %xmm2, %xmm2  # xmm2 = beta*C + alpha*sum
    
    # Store back
    vmovsd  %xmm2, (%rbx)
    
    inc     %r9
    jmp     .Lj_loop
    
.Lj_done:
    inc     %r8
    jmp     .Li_loop
    
.Ldone:
    vzeroupper
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
