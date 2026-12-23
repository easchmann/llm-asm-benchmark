    .text
    .globl gemm
    .type gemm, @function

gemm:
    # void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
    # System V calling convention:
    #   %rdi = ni
    #   %rsi = nj
    #   %rdx = nk
    #   %rcx = alpha (in %xmm0)
    #   %r8  = beta  (in %xmm1)
    #   %r9  = C
    #   %stack = A (7th arg)
    #   %stack = B (8th arg)
    
    # Actually, for double args in System V:
    # First 8 integer/pointer args: RDI, RSI, RDX, RCX, R8, R9, R10, R11
    # But floating point args go in XMM registers.
    # For 8 args: ni, nj, nk are int (RDI, RSI, RDX), alpha is double (XMM0), beta is double (XMM1), C is ptr (RCX?), wait...
    
    # Let me re-check: In System V AMD64 ABI:
    # - Integer/pointer args: RDI, RSI, RDX, RCX, R8, R9, R10, R11
    # - Floating point (SSE) args: XMM0, XMM1, XMM2, XMM3, XMM4, XMM5, XMM6, XMM7
    # 
    # The args in order:
    # 1. long ni          -> RDI
    # 2. long nj          -> RSI
    # 3. long nk          -> RDX
    # 4. double alpha     -> XMM0
    # 5. double beta      -> XMM1
    # 6. double *C        -> RCX (6th int/ptr arg)
    # 7. const double *A  -> R8  (7th int/ptr arg)
    # 8. const double *B  -> R9  (8th int/ptr arg)
    
    # Wait, let me count again. The first 6 integer/pointer args go in RDI, RSI, RDX, RCX, R8, R9.
    # But alpha and beta are doubles, so they go in XMM0 and XMM1.
    # So the integer/pointer args are: ni, nj, nk, C, A, B
    # That's 6 int/ptr args: RDI=ni, RSI=nj, RDX=nk, RCX=C, R8=A, R9=B
    # And XMM0=alpha, XMM1=beta
    
    # Let's save callee-saved registers
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    
    movq    %rdi, %r11      # r11 = ni
    movq    %rsi, %r10      # r10 = nj
    movq    %rdx, %r9       # r9 = nk
    
    # C is in RCX, A in R8, B in R9... wait, R9 was nk. Let me re-read.
    # RDI=ni, RSI=nj, RDX=nk, RCX=C, R8=A, R9=B
    # But I moved RDX to R9 (nk), so I need to save C, A, B before overwriting.
    
    # Let me redo:
    movq    %rdi, %r11      # r11 = ni
    movq    %rsi, %r10      # r10 = nj
    movq    %rdx, %r9       # r9 = nk (but R9 was B! Need to save B first)
    
    # Oops, I need to be more careful. Let me save all at once.
    
    # Actually let me restart the register assignments:
    # ni = RDI
    # nj = RSI  
    # nk = RDX
    # alpha = XMM0
    # beta = XMM1
    # C = RCX
    # A = R8
    # B = R9
    
    # I already pushed some regs. Let me fix:
    # I pushed rbp, r15, r14, r13, r12, r11, r10, r9, r8
    # Now:
    movq    %rdi, %r11      # r11 = ni
    movq    %rsi, %r10      # r10 = nj
    movq    %rdx, %r9       # r9 = nk
    movq    %rcx, %r8       # r8 = C  (but R8 was A! I already pushed R8, so I can use it)
    # Wait, I pushed R8 and R9 already. So I can reuse them.
    # Let me reassign:
    movq    %rdi, %r11      # ni
    movq    %rsi, %r10      # nj
    movq    %rdx, %r9       # nk
    # C was in RCX, A was in R8, B was in R9
    # I pushed R8 and R9, so their original values are on stack. But I overwrote R9 with nk.
    # Let me just reload from stack if needed. Actually, I should have saved them differently.
    
    # This is getting messy. Let me restart cleanly.
    
    # I'll pop and redo:
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    
    # Now start fresh:
    # RDI=ni, RSI=nj, RDX=nk, XMM0=alpha, XMM1=beta, RCX=C, R8=A, R9=B
    
    # Save all callee-saved and some useful registers
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    
    # Assign to callee-saved registers
    movq    %rdi, %r15      # r15 = ni
    movq    %rsi, %r14      # r14 = nj
    movq    %rdx, %r13      # r13 = nk
    movq    %rcx, %r12      # r12 = C
    movq    %r8, %r11       # r11 = A
    movq    %r9, %r10       # r10 = B
    
    # alpha in XMM0, beta in XMM1 - save these
    movapd  %xmm0, (%rsp)           # save alpha
    movapd  %xmm1, 16(%rsp)         # save beta
    
    # Main loop: for i = 0 to ni-1
    # For each i, we process a row
    
    # i loop
    xorq    %rax, %rax              # rax = i = 0
    
    .L_outer_i:
        cmpq    %rax, %r15
        jge     .L_done_i            # if i >= ni, done
        
        # For this row i, first: C[i][j] = beta * C[i][j] for all j
        # C pointer for row i: C + i * nj
        movq    %r14, %rcx
        imulq   %rax, %rcx          # rcx = i * nj
        leaq    (%r12, %rcx, 8), %rcx  # rcx = C + i*nj*8 = pointer to C[i][0]
        
        # j loop for beta scaling
        xorq    %rbx, %rbx          # rbx = j = 0
        .L_beta_loop:
            cmpq    %rbx, %r14
            jge     .L_beta_done
            # C[i][j] = beta * C[i][j]
            movsd   8(%rcx, %rbx, 8), %xmm2   # C[i][j]
            mulsd   16(%rsp), %xmm2            # beta * C[i][j]
            movsd   %xmm2, 8(%rcx, %rbx, 8)   # C[i][j] = result
            incq    %rbx
            jmp     .L_beta_loop
        .L_beta_done:
        
        # Now k loop: for k = 0 to nk-1
        xorq    %rdx, %rdx          # rdx = k = 0
        .L_k_loop:
            cmpq    %rdx, %r13
            jge     .L_k_done
        
            # Load A[i][k]
            # A is ni x nk, row-major. A[i][k] is at A + i*nk + k
            movq    %r13, %rcx
            imulq   %rax, %rcx          # rcx = i * nk
            addq    %rdx, %rcx          # rcx = i*nk + k
            movsd   (%r11, %rcx, 8), %xmm3   # xmm3 = A[i][k]
            
            # j loop: for j = 0 to nj-1
            # C[i][j] += alpha * A[i][k] * B[k][j]
            # B is nk x nj, row-major. B[k][j] is at B + k*nj + j
            xorq    %rbx, %rbx          # rbx = j = 0
            .L_j_loop:
                cmpq    %rbx, %r14
                jge     .L_j_done
                
                # Load B[k][j]
                movq    %r14, %rcx
                imulq   %rdx, %rcx          # rcx = k * nj
                addq    %rbx, %rcx          # rcx = k*nj + j
                movsd   (%r10, %rcx, 8), %xmm4   # xmm4 = B[k][j]
                
                # Compute alpha * A[i][k] * B[k][j]
                mulsd   %xmm4, %xmm3        # xmm3 = A[i][k] * B[k][j]
                mulsd   (%rsp), %xmm3       # xmm3 = alpha * A[i][k] * B[k][j]
                
                # C[i][j] += xmm3
                # C[i][j] is at C + i*nj + j
                movq    %r14, %rcx
                imulq   %rax, %rcx          # rcx = i * nj
                addq    %rbx, %rcx          # rcx = i*nj + j
                addsd   %xmm3, (%r12, %rcx, 8)  # C[i][j] += alpha*A[i][k]*B[k][j]
                
                incq    %rbx
                jmp     .L_j_loop
            .L_j_done:
            
            incq    %rdx
            jmp     .L_k_loop
        .L_k_done:
        
        incq    %rax
        jmp     .L_outer_i
    
    .L_done_i:
    # Restore stack
    # We saved: rbp, r15, r14, r13, r12, r11, r10, r9, r8, then alpha (16 bytes), beta (16 bytes)
    # That's 9 pushq + 32 bytes = 72 + 32 = 104 bytes... wait
    # 9 pushq = 72 bytes, plus 16+16 = 32 bytes for the two movapd
    # Total = 104 bytes
    addq    $104, %rsp
    
    ret
    
    .size gemm, .-gemm
