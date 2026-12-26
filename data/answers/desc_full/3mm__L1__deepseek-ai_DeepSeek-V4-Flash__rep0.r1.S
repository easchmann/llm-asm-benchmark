    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
    # r9 = E, 8(%rbp)=A, 16(%rbp)=B, 24(%rbp)=F, 32(%rbp)=C, 40(%rbp)=D, 48(%rbp)=G

    # Save sizes
    movq    %rdi, %r12         # r12 = ni
    movq    %rsi, %r13         # r13 = nj
    movq    %rdx, %r14         # r14 = nk
    movq    %rcx, %r15         # r15 = nl
    movq    %r8,  %rbx         # rbx = nm

    # Load pointers
    movq    %r9, %r9           # r9 = E
    movq    8(%rbp), %rdi      # rdi = A
    movq    16(%rbp), %rsi     # rsi = B
    movq    24(%rbp), %rdx     # rdx = F
    movq    32(%rbp), %rcx     # rcx = C
    movq    40(%rbp), %r8      # r8 = D
    movq    48(%rbp), %r11     # r11 = G

    # First multiplication: E = A * B  (ni x nk) * (nk x nj) -> ni x nj
    xorq    %rax, %rax
    movq    %r12, %rdi         # i loop over ni
.Li1:
    xorq    %r10, %r10         # j loop over nj
.Lj1:
    xorps   %xmm0, %xmm0
    xorq    %rsi, %rsi         # k loop over nk
.Lk1:
    # E[i][j] += A[i*nk + k] * B[k*nj + j]
    movq    %rdi, %rax
    imulq   %r14, %rax         # i*nk
    addq    %rsi, %rax         # i*nk + k
    movsd   (%rdi,%rax,8), %xmm1   # A[...] -- wait, rdi is loaded with A but we're using it for i loop counter
    # Need to use different registers for loop counters vs pointers
    
    # Let me restructure - use 8-byte registers for loop counters and pointers
    # Actually, let me save pointers in memory or use callee-saved regs properly

    # I'll use:
    # r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm
    # rdi=A, rsi=B, rdx=F, rcx=C, r8=D, r9=E, r11=G
    # Use rax, r10 as temporaries, and use stack for loop counters if needed

    # Let me redo this properly:

    # Reset loop counters - we need separate ones
    # Use rbp-8 etc for loop counters if needed
    # Actually, let me use callee-saved registers for loop counters

    # I'll store:
    # r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm
    # rdi=A, rsi=B, rdx=F, rcx=C, r8=D, r9=E, r11=G
    # Use rbp-16, rbp-24, rbp-32 for loop counters i,j,k

    # Actually, let me just recompute properly:

    # First multiplication: E = A * B
    # Use i in rbp-16, j in rbp-24, k in rbp-32
    movq    $0, -16(%rbp)      # i = 0
.Li1:
    movq    -16(%rbp), %rax
    cmpq    %r12, %rax
    jge     .Li1_done
    movq    $0, -24(%rbp)      # j = 0
.Lj1:
    movq    -24(%rbp), %rax
    cmpq    %r13, %rax
    jge     .Lj1_done
    xorps   %xmm0, %xmm0
    movq    $0, -32(%rbp)      # k = 0
.Lk1:
    movq    -32(%rbp), %rax
    cmpq    %r14, %rax
    jge     .Lk1_done
    # E[i][j] += A[i*nk + k] * B[k*nj + j]
    movq    -16(%rbp), %rax   # i
    imulq   %r14, %rax         # i*nk
    addq    -32(%rbp), %rax    # + k
    movsd   (%rdi,%rax,8), %xmm1  # A[i*nk+k]
    
    movq    -32(%rbp), %rax    # k
    imulq   %r13, %rax         # k*nj
    addq    -24(%rbp), %rax    # + j
    movsd   (%rsi,%rax,8), %xmm2  # B[k*nj+j]
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    -32(%rbp)
    jmp     .Lk1
.Lk1_done:
    # Store E[i][j]
    movq    -16(%rbp), %rax    # i
    imulq   %r13, %rax         # i*nj
    addq    -24(%rbp), %rax    # + j
    movsd   %xmm0, (%r9,%rax,8)
    incq    -24(%rbp)
    jmp     .Lj1
.Lj1_done:
    incq    -16(%rbp)
    jmp     .Li1
.Li1_done:

    # Second multiplication: F = C * D  (nj x nm) * (nm x nl) -> nj x nl
    movq    $0, -16(%rbp)      # i = 0 (over nj)
.Li2:
    movq    -16(%rbp), %rax
    cmpq    %r13, %rax
    jge     .Li2_done
    movq    $0, -24(%rbp)      # j = 0 (over nl)
.Lj2:
    movq    -24(%rbp), %rax
    cmpq    %r15, %rax
    jge     .Lj2_done
    xorps   %xmm0, %xmm0
    movq    $0, -32(%rbp)      # k = 0 (over nm)
.Lk2:
    movq    -32(%rbp), %rax
    cmpq    %rbx, %rax
    jge     .Lk2_done
    # F[i][j] += C[i*nm + k] * D[k*nl + j]
    movq    -16(%rbp), %rax   # i
    imulq   %rbx, %rax         # i*nm
    addq    -32(%rbp), %rax    # + k
    movsd   (%rcx,%rax,8), %xmm1  # C[i*nm+k]
    
    movq    -32(%rbp), %rax    # k
    imulq   %r15, %rax         # k*nl
    addq    -24(%rbp), %rax    # + j
    movsd   (%r8,%rax,8), %xmm2  # D[k*nl+j]
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    -32(%rbp)
    jmp     .Lk2
.Lk2_done:
    # Store F[i][j]
    movq    -16(%rbp), %rax    # i
    imulq   %r15, %rax         # i*nl
    addq    -24(%rbp), %rax    # + j
    movsd   %xmm0, (%rdx,%rax,8)
    incq    -24(%rbp)
    jmp     .Lj2
.Lj2_done:
    incq    -16(%rbp)
    jmp     .Li2
.Li2_done:

    # Third multiplication: G = E * F (ni x nj) * (nj x nl) -> ni x nl
    movq    $0, -16(%rbp)      # i = 0 (over ni)
.Li3:
    movq    -16(%rbp), %rax
    cmpq    %r12, %rax
    jge     .Li3_done
    movq    $0, -24(%rbp)      # j = 0 (over nl)
.Lj3:
    movq    -24(%rbp), %rax
    cmpq    %r15, %rax
    jge     .Lj3_done
    xorps   %xmm0, %xmm0
    movq    $0, -32(%rbp)      # k = 0 (over nj)
.Lk3:
    movq    -32(%rbp), %rax
    cmpq    %r13, %rax
    jge     .Lk3_done
    # G[i][j] += E[i*nj + k] * F[k*nl + j]
    movq    -16(%rbp), %rax   # i
    imulq   %r13, %rax         # i*nj
    addq    -32(%rbp), %rax    # + k
    movsd   (%r9,%rax,8), %xmm1  # E[i*nj+k]
    
    movq    -32(%rbp), %rax    # k
    imulq   %r15, %rax         # k*nl
    addq    -24(%rbp), %rax    # + j
    movsd   (%rdx,%rax,8), %xmm2  # F[k*nl+j]
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    -32(%rbp)
    jmp     .Lk3
.Lk3_done:
    # Store G[i][j]
    movq    -16(%rbp), %rax    # i
    imulq   %r15, %rax         # i*nl
    addq    -24(%rbp), %rax    # + j
    movsd   %xmm0, (%r11,%rax,8)
    incq    -24(%rbp)
    jmp     .Lj3
.Lj3_done:
    incq    -16(%rbp)
    jmp     .Li3
.Li3_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
