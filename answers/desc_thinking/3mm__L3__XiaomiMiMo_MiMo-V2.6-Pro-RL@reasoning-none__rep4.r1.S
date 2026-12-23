    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack layout after pushes (all offsets relative to %rsp):
    # 0(%rsp)  = saved rbx
    # 8(%rsp)  = saved rbp
    # 16(%rsp) = saved r12
    # 24(%rsp) = saved r13
    # 32(%rsp) = saved r14
    # 40(%rsp) = saved r15
    # 48(%rsp) = return address
    # 56(%rsp) = arg7  -> A
    # 64(%rsp) = arg8  -> B
    # 72(%rsp) = arg9  -> E
    # 80(%rsp) = arg10 -> F
    # 88(%rsp) = arg11 -> C
    # 96(%rsp) = arg12 -> D
    # 104(%rsp)= arg13 -> G

    # Load stack pointers and save dimensions
    movq    56(%rsp), %r10      # A
    movq    64(%rsp), %r11      # B
    movq    72(%rsp), %r15      # E
    movq    80(%rsp), %r12      # F
    movq    88(%rsp), %r13      # C
    movq    96(%rsp), %r14      # D
    movq    104(%rsp), %r8      # G

    movq    %rdi, %r9           # ni (save)
    # RSI = nj, RDX = nk, RCX = nl, ARG8(nm) is on stack?
    # Wait, argument passing:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # ... Hold on, the function signature is:
    # void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
    # Wait, 5 register args (ni, nj, nk, nl, nm), then pointers on stack!
    # My previous code was correct about stack args.
    
    # Register mapping after loading from stack:
    # r8 = nm
    # r9 = ni (save)
    # E is at 72(%rsp)
    # G is at 104(%rsp)
    
    # Let's register allocate properly:
    # r8 = nm (then G)
    # r9 = ni
    # rbx = ni (callee-saved)
    # rbp = nj
    # rsi = nj (or keep in rbp)
    # rdx = nk
    # rcx = nl
    # r10 = A
    # r11 = B
    # r12 = F
    # r13 = C
    # r14 = D
    # r15 = E
    # The final G is at 104(%rsp)

    # Save ni and nm
    movq    %rdi, %rbx          # rbx = ni
    # rbp is not used yet, let's use it for nj
    movq    %rsi, %rbp          # rbp = nj
    movq    %r8, %r9            # r9 = nm
    movq    104(%rsp), %r8      # r8 = G pointer
    # Now:
    # rbx = ni, rbp = nj, rdx = nk, rcx = nl, r9 = nm
    # r10 = A, r11 = B, r12 = F, r13 = C, r14 = D
    # r15 = E, r8 = G

    # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
    # Part 1: E = A * B
    # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
    
    xorq    %rdi, %rdi          # i = 0
.Lp1_i:
    cmpq    %rdi, %rbx
    je      .Lp1_done

    # Zero row E[i, :]
    movq    %rdi, %rax
    imulq   %rbp, %rax          # rax = i * nj
    leaq    (%r15, %rax, 8), %rax  # rax = &E[i, 0]
    
    xorq    %rsi, %rsi
.Lp1_zero:
    cmpq    %rsi, %rbp
    je      .Lp1_zero_done
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbp, %rcx
    subq    %rsi, %rcx
    cmpq    $4, %rcx
    jb      .Lp1_zero_s
    vmovupd %ymm0, (%rax, %rsi, 8)
    addq    $4, %rsi
    jmp     .Lp1_zero
.Lp1_zero_s:
    vmovsd  %xmm0, (%rax, %rsi, 8)
    addq    $1, %rsi
    jmp     .Lp1_zero
.Lp1_zero_done:

    # k loop
    movq    %r9, %rcx           # scratch: r9 was nm, save to rcx temporarily? No, r9 = nm, but nk is in rdx!
    xorq    %rsi, %rsi          # k = 0
.Lp1_k:
    cmpq    %rsi, %rdx
    je      .Lp1_i_end
    
    # Load A[i, k] and broadcast
    movq    %rdi, %r8
    imulq   %rdx, %r8
    addq    %rsi, %r8
    vmovsd  (%r10, %r8, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    xorq    %rax, %rax
.Lp1_j:
    cmpq    %rax, %rbp
    je      .Lp1_k_end
    
    # B[k, j] and E[i, j]
    movq    %rsi, %r8
    imulq   %rbp, %r8
    addq    %rax, %r8
    
    movq    %rdi, %rcx
    imulq   %rbp, %rcx
    addq    %rax, %rcx
    
    vmovupd (%r11, %r8, 8), %ymm1
    vmovupd (%r15, %rcx, 8), %ymm2
    
    vmulpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r15, %rcx, 8)
    
    addq    $4, %rax
    jmp     .Lp1_j
    
.Lp1_k_end:
    addq    $1, %rsi
    jmp     .Lp1_k

.Lp1_i_end:
    addq    $1, %rdi
    jmp     .Lp1_i

.Lp1_done:
    # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
    # Part 2: F = C * D
    # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
    
    xorq    %rdi, %rdi
.Lp2_i:
    cmpq    %rdi, %rbp
    je      .Lp2_done

    # Zero row F[i, :]
    movq    %rdi, %rax
    imulq   %rcx, %rax
    leaq    (%r12, %rax, 8), %rax
    
    xorq    %rsi, %rsi
.Lp2_zero:
    cmpq    %rsi, %rcx
    je      .Lp2_zero_done
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovsd  %xmm0, (%rax, %rsi, 8)
    addq    $1, %rsi
    jmp     .Lp2_zero
.Lp2_zero_done:

    movq    %r9, %r8            # save nm
    xorq    %rsi, %rsi
.Lp2_k:
    cmpq    %rsi, %r8
    je      .Lp2_i_end
    
    # Load C[i, k]
    movq    %rdi, %rbx
    imulq   %r8, %rbx
    addq    %rsi, %rbx
    vmovsd  (%r13, %rbx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    xorq    %rax, %rax
.Lp2_j:
    cmpq    %rax, %rcx
    je      .Lp2_k_end
    
    movq    %rsi, %rbx
    imulq   %rcx, %rbx
    addq    %rax, %rbx
    
    movq    %rdi, %rbp
    imulq   %rcx, %rbp
    addq    %rax, %rbp
    
    vmovupd (%r14, %rbx, 8), %ymm1
    vmovupd (%r12, %rbp, 8), %ymm2
    
    vmulpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r12, %rbp, 8)
    
    addq    $4, %rax
    jmp     .Lp2_j
    
.Lp2_k_end:
    addq    $1, %rsi
    jmp     .Lp2_k
    
.Lp2_i_end:
    addq    $1, %rdi
    jmp     .Lp2_i

.Lp2_done:
    # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
    # Part 3: G = E * F
    # # # # # # # # # # # # # # # # # # # # # # # # # # # # # # #
    
    xorq    %rdi, %rdi
.Lp3_i:
    cmpq    %rdi, %r9
    je      .Lepilogue

    # Zero G row
    movq    %rdi, %rax
    imulq   %rcx, %rax
    leaq    (%r15, %rax, 8), %rax
    
    xorq    %rsi, %rsi
.Lp3_zero:
    cmpq    %rsi, %rcx
    je      .Lp3_zero_done
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax, %rsi, 8)
    addq    $4, %rsi
    jmp     .Lp3_zero
.Lp3_zero_done:

    movq    %rbp, %rbx          # save nj
    xorq    %rsi, %rsi
.Lp3_k:
    cmpq    %rsi, %rbp
    je      .Lp3_i_end
    
    # Load E[i, k]
    movq    %rdi, %r8
    imulq   %rbp, %r8
    addq    %rsi, %r8
    vmovsd  (%r15, %r8, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    xorq    %rax, %rax
.Lp3_j:
    cmpq    %rax, %rcx
    je      .Lp3_k_end
    
    movq    %rsi, %r8
    imulq   %rcx, %r8
    addq    %rax, %r8
    
    movq    %rdi, %rbp
    imulq   %rcx, %rbp
    addq    %rax, %rbp
    
    vmovupd (%r12, %r8, 8), %ymm1
    vmovupd (%r15, %rbp, 8), %ymm2
    
    vmulpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r15, %rbp, 8)
    
    addq    $4, %rax
    jmp     .Lp3_j
    
.Lp3_k_end:
    addq    $1, %rsi
    jmp     .Lp3_k
    
.Lp3_i_end:
    addq    $1, %rdi
    jmp     .Lp3_i

.Lepilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
