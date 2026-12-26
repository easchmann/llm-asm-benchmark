    .globl gesummv
    .type gesummv, @function

gesummv:
    # void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
    #
    # System V ABI:
    #   rdi = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rdx = A
    #   r8  = B
    #   r9  = tmp
    #   [rsp+0] = x
    #   [rsp+8] = y
    
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    
    # Stack layout after pushes (rbp is at old rsp):
    #   [rbp+0]  = old rbp
    #   [rbp-8]  = rbx
    #   [rbp-16] = r12
    #   [rbp-24] = r13
    #   [rbp-32] = r14
    #   [rbp-40] = r15
    #   [rbp-48] = r11
    #   [rbp-56] = x (7th arg)
    #   [rbp-64] = y (8th arg)
    
    movq    -56(%rbp), %r12    # x pointer
    movq    -64(%rbp), %r13    # y pointer
    
    # Save arguments
    movq    %rdi, %r14         # n
    movq    %rdx, %r15         # A pointer
    movq    %r8, %rbx          # B pointer
    # r9 = tmp pointer
    # xmm0 = alpha
    # xmm1 = beta
    
    testq   %r14, %r14
    je      .Lfinish
    
    # ============================================================
    # Phase 1: tmp = A * x
    # For i = 0 to n-1:
    #   tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    # ============================================================
    
    movq    $0, %rcx           # i = 0
    
.Lrow_loop:
    cmpq    %r14, %rcx
    je      .Lrow_done
    
    # Compute pointer to start of row i in A: A + i*n*8
    movq    %r14, %rax         # n
    imulq   %rcx, %rax         # i * n
    shlq    $3, %rax           # i * n * 8
    leaq    (%r15, %rax), %rsi  # rsi = &A[i*n]
    
    # Compute dot product of A row (rsi) and x (r12), length n (r14)
    xorpd   %xmm2, %xmm2       # accumulator = 0
    
    movq    %r12, %rdi         # x_ptr
    movq    %r14, %rdx         # count = n
    
.Ldot_loop:
    testq   %rdx, %rdx
    je      .Ldot_end
    
    decq    %rdx
    
    # Load A[i*n + j] where j = rdx
    movsd   (%rsi, %rdx, 8), %xmm3
    # Load x[j]
    movsd   (%rdi, %rdx, 8), %xmm4
    
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    
    jmp     .Ldot_loop
    
.Ldot_end:
    # Store tmp[i] = xmm2
    leaq    (%r9, %rcx, 8), %rdi
    movsd   %xmm2, (%rdi)
    
    incq    %rcx
    jmp     .Lrow_loop
    
.Lrow_done:
    # ============================================================
    # Phase 2: y = alpha * tmp
    # For i = 0 to n-1:
    #   y[i] = alpha * tmp[i]
    # ============================================================
    
    movapd  %xmm0, %xmm5       # save alpha
    
    movq    $0, %rcx
    
.Lphase2_loop:
    cmpq    %r14, %rcx
    je      .Lphase2_done
    
    leaq    (%r9, %rcx, 8), %rdi    # &tmp[i]
    leaq    (%r13, %rcx, 8), %rdx   # &y[i]
    
    movsd   (%rdi), %xmm3
    mulsd   %xmm5, %xmm3
    movsd   %xmm3, (%rdx)
    
    incq    %rcx
    jmp     .Lphase2_loop
    
.Lphase2_done:
    # ============================================================
    # Phase 3: y += beta * B * x
    # For i = 0 to n-1:
    #   y[i] += beta * sum_{j=0}^{n-1} B[i*n+j] * x[j]
    # ============================================================
    
    movapd  %xmm1, %xmm5       # save beta
    
    movq    $0, %rcx
    
.Lphase3_loop:
    cmpq    %r14, %rcx
    je      .Lphase3_done
    
    # Compute pointer to start of row i in B: B + i*n*8
    movq    %r14, %rax         # n
    imulq   %rcx, %rax         # i * n
    shlq    $3, %rax           # i * n * 8
    leaq    (%rbx, %rax), %rsi  # rsi = &B[i*n]
    
    # Compute dot product of B row (rsi) and x (r12), length n (r14)
    xorpd   %xmm2, %xmm2
    
    movq    %r12, %rdi         # x_ptr
    movq    %r14, %rdx         # count = n
    
.Ldot_loop3:
    testq   %rdx, %rdx
    je      .Ldot_end3
    
    decq    %rdx
    
    movsd   (%rsi, %rdx, 8), %xmm3
    movsd   (%rdi, %rdx, 8), %xmm4
    
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    
    jmp     .Ldot_loop3
    
.Ldot_end3:
    # y[i] += beta * dot
    leaq    (%r13, %rcx, 8), %rdx
    movsd   (%rdx), %xmm3      # load y[i]
    mulsd   %xmm5, %xmm2       # beta * dot
    addsd   %xmm3, %xmm2       # y[i] + beta*dot
    movsd   %xmm2, (%rdx)
    
    incq    %rcx
    jmp     .Lphase3_loop
    
.Lphase3_done:
    jmp     .Lfinish
    
.Lfinish:
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
