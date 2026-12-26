.text
.globl mm2
mm2:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Arguments:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, 16(%rbp)=B, 24(%rbp)=C, 32(%rbp)=D
    
    # Save dimensions in callee-saved registers (but we need to be careful)
    # We'll use r12-r15 for the dimensions
    movq    %rdi, %r12       # ni
    movq    %rsi, %r13       # nj
    movq    %rdx, %r14       # nk
    movq    %rcx, %r15       # nl
    
    # Save alpha and beta on the stack
    pushq   %rax              # temporary
    vmovsd  %xmm0, 0(%rsp)    # alpha
    pushq   %rax              # temporary  
    vmovsd  %xmm1, 0(%rsp)    # beta
    
    # Get pointers to B, C, D
    movq    16(%rbp), %r8    # B
    movq    24(%rbp), %r9    # C
    movq    32(%rbp), %r10   # D
    
    # First loop: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
    xorl    %r11d, %r11d     # i = 0
.L1i_loop:
    cmpq    %r12, %r11
    jge     .L1i_end
    
    movq    %r11, %rax
    imulq   %r14, %rax       # i*nk (A row offset)
    movq    %r11, %rcx
    imulq   %r13, %rcx       # i*nj (tmp row offset)
    
    xorl    %esi, %esi       # j = 0
.L1j_loop:
    cmpq    %r13, %rsi
    jge     .L1j_end
    
    vxorpd  %xmm2, %xmm2, %xmm2  # sum = 0
    xorl    %edx, %edx       # k = 0
    
.L1k_loop:
    cmpq    %r14, %rdx
    jge     .L1k_end
    
    # Load A[i*nk + k]
    movq    %rax, %rdi
    addq    %rdx, %rdi
    vmovsd  (%r9, %rdi, 8), %xmm0
    
    # Load B[k*nj + j]
    movq    %rdx, %rdi
    imulq   %r13, %rdi
    addq    %rsi, %rdi
    vmovsd  (%r8, %rdi, 8), %xmm1
    
    vmulsd  %xmm1, %xmm0, %xmm0
    vmulsd  8(%rsp), %xmm0, %xmm0  # * alpha (at rsp+8)
    vaddsd  %xmm0, %xmm2, %xmm2
    
    incq    %rdx
    jmp     .L1k_loop
.L1k_end:
    
    # Store tmp[i*nj + j] = sum
    movq    %rcx, %rdi
    addq    %rsi, %rdi
    vmovsd  %xmm2, (%rbx, %rdi, 8)
    
    incq    %rsi
    jmp     .L1j_loop
.L1j_end:
    incq    %r11
    jmp     .L1i_loop
.L1i_end:

    # Second loop: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
    xorl    %r11d, %r11d     # i = 0
.L2i_loop:
    cmpq    %r12, %r11
    jge     .L2i_end
    
    movq    %r11, %rax
    imulq   %r15, %rax       # i*nl (D row offset)
    movq    %r11, %rcx
    imulq   %r13, %rcx       # i*nj (tmp row offset)
    
    xorl    %esi, %esi       # j = 0
.L2j_loop:
    cmpq    %r15, %rsi
    jge     .L2j_end
    
    # Load D[i*nl + j]
    movq    %rax, %rdi
    addq    %rsi, %rdi
    vmovsd  (%r10, %rdi, 8), %xmm2
    vmulsd  0(%rsp), %xmm2, %xmm2  # * beta (at rsp)
    
    xorl    %edx, %edx       # k = 0
.L2k_loop:
    cmpq    %r13, %rdx
    jge     .L2k_end
    
    # Load tmp[i*nj + k]
    movq    %rcx, %rdi
    addq    %rdx, %rdi
    vmovsd  (%rbx, %rdi, 8), %xmm0
    
    # Load C[k*nl + j]
    movq    %rdx, %rdi
    imulq   %r15, %rdi
    addq    %rsi, %rdi
    vmovsd  (%r9, %rdi, 8), %xmm1
    
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    
    incq    %rdx
    jmp     .L2k_loop
.L2k_end:
    
    # Store D[i*nl + j]
    movq    %rax, %rdi
    addq    %rsi, %rdi
    vmovsd  %xmm2, (%r10, %rdi, 8)
    
    incq    %rsi
    jmp     .L2j_loop
.L2j_end:
    incq    %r11
    jmp     .L2i_loop
.L2i_end:

    # Restore stack
    addq    $16, %rsp        # remove saved alpha and beta
    
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
