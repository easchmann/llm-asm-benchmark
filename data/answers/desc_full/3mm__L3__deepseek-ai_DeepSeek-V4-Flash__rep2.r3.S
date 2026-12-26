    .text
    .globl mm3
    .type mm3, @function

mm3:
    push    %rbp
    mov     %rsp, %rbp
    sub     $80, %rsp
    
    # Save callee-saved registers we'll use
    mov     %rbx, -8(%rbp)
    mov     %r12, -16(%rbp)
    mov     %r13, -24(%rbp)
    mov     %r14, -32(%rbp)
    mov     %r15, -40(%rbp)
    
    # Save our parameters in callee-saved registers
    mov     %rdi, %r12          # ni
    mov     %rsi, %r13          # nj
    mov     %rdx, %r14          # nk
    mov     %rcx, %r15          # nl
    mov     %r8, %rbx           # nm
    
    # Get pointers from stack
    mov     16(%rbp), %rax      # A
    mov     24(%rbp), %rdx      # B
    mov     40(%rbp), %r8       # C
    mov     48(%rbp), %r9       # D
    mov     56(%rbp), %r10      # G
    
    # Store pointers in local stack space
    mov     %rax, -48(%rbp)     # A
    mov     %rdx, -56(%rbp)     # B
    mov     %r8, -64(%rbp)      # C
    mov     %r9, -72(%rbp)      # D
    mov     %r10, -80(%rbp)     # G
    mov     %r9, -88(%rbp)      # E pointer (rdi = r9 for E)
    
    # r9 = E pointer from argument 6
    mov     32(%rbp), %rax      # F
    mov     %rax, -96(%rbp)     # F pointer
    
    # Set E pointer from r9 (still valid)
    mov     %r9, -88(%rbp)      # This is wrong, E is arg 6
    # Fix: E is at 16(%rbp)? No: 
    # stack layout after call: 
    # 16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=F, 40(%rbp)=C, 48(%rbp)=D, 56(%rbp)=G
    # E is in r9 register
    
    mov     %r9, -88(%rbp)      # E is in r9
    
    # Step 1: Compute E = A * B (E is ni x nj)
    mov     -88(%rbp), %r11     # E base pointer
    xor     %r10, %r10          # i = 0
.Lloop_i1:
    xor     %r9, %r9            # j = 0
.Lloop_j1:
    xorpd   %xmm0, %xmm0        # sum = 0
    xor     %r8, %r8            # k = 0
.Lloop_k1:
    # A[i][k] = A + (i*nk + k)*8
    mov     -48(%rbp), %rax
    mov     %r12, %rcx
    imul    %r14, %rcx          # i*nk
    add     %r8, %rcx
    movsd   (%rax,%rcx,8), %xmm1
    
    # B[k][j] = B + (k*nj + j)*8
    mov     -56(%rbp), %rax
    mov     %r8, %rcx
    imul    %r13, %rcx          # k*nj
    add     %r9, %rcx
    movsd   (%rax,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    inc     %r8
    cmp     %r14, %r8
    jl      .Lloop_k1
    
    # Store E[i][j]
    mov     %r11, %rax
    mov     %r12, %rcx
    imul    %r13, %rcx          # i*nj
    add     %r9, %rcx
    movsd   %xmm0, (%rax,%rcx,8)
    
    inc     %r9
    cmp     %r13, %r9
    jl      .Lloop_j1
    inc     %r10
    cmp     %r12, %r10
    jl      .Lloop_i1
    
    # Step 2: Compute F = C * D (F is nj x nl)
    # F pointer is at -96(%rbp)
    mov     -96(%rbp), %r11     # F base pointer
    xor     %r10, %r10          # i = 0
.Lloop_i2:
    xor     %r9, %r9            # j = 0
.Lloop_j2:
    xorpd   %xmm0, %xmm0        # sum = 0
    xor     %r8, %r8            # k = 0
.Lloop_k2:
    # C[i][k] = C + (i*nm + k)*8
    mov     -64(%rbp), %rax
    mov     %r10, %rcx
    imul    %rbx, %rcx          # i*nm
    add     %r8, %rcx
    movsd   (%rax,%rcx,8), %xmm1
    
    # D[k][j] = D + (k*nl + j)*8
    mov     -72(%rbp), %rax
    mov     %r8, %rcx
    imul    %r15, %rcx          # k*nl
    add     %r9, %rcx
    movsd   (%rax,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    inc     %r8
    cmp     %rbx, %r8
    jl      .Lloop_k2
    
    # Store F[i][j]
    mov     %r11, %rax
    mov     %r10, %rcx
    imul    %r15, %rcx          # i*nl
    add     %r9, %rcx
    movsd   %xmm0, (%rax,%rcx,8)
    
    inc     %r9
    cmp     %r15, %r9
    jl      .Lloop_j2
    inc     %r10
    cmp     %r13, %r10
    jl      .Lloop_i2
    
    # Step 3: Compute G = E * F (G is ni x nl)
    mov     -80(%rbp), %r11     # G base pointer
    xor     %r10, %r10          # i = 0
.Lloop_i3:
    xor     %r9, %r9            # j = 0
.Lloop_j3:
    xorpd   %xmm0, %xmm0        # sum = 0
    xor     %r8, %r8            # k = 0
.Lloop_k3:
    # E[i][k] = E + (i*nj + k)*8
    mov     -88(%rbp), %rax
    mov     %r12, %rcx
    imul    %r13, %rcx          # i*nj
    add     %r8, %rcx
    movsd   (%rax,%rcx,8), %xmm1
    
    # F[k][j] = F + (k*nl + j)*8
    mov     -96(%rbp), %rax
    mov     %r8, %rcx
    imul    %r15, %rcx          # k*nl
    add     %r9, %rcx
    movsd   (%rax,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    inc     %r8
    cmp     %r13, %r8
    jl      .Lloop_k3
    
    # Store G[i][j]
    mov     %r11, %rax
    mov     %r12, %rcx
    imul    %r15, %rcx          # i*nl
    add     %r9, %rcx
    movsd   %xmm0, (%rax,%rcx,8)
    
    inc     %r9
    cmp     %r15, %r9
    jl      .Lloop_j3
    inc     %r10
    cmp     %r12, %r10
    jl      .Lloop_i3
    
    # Restore callee-saved registers
    mov     -8(%rbp), %rbx
    mov     -16(%rbp), %r12
    mov     -24(%rbp), %r13
    mov     -32(%rbp), %r14
    mov     -40(%rbp), %r15
    leave
    ret
    .size mm3, .-mm3
