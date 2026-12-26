    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Save dimensions in callee-saved registers
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl
    movq    %r8,  %rbx          # nm

    # Load pointers from stack
    movq    16(%rbp), %r8       # A
    movq    24(%rbp), %r9       # B
    movq    32(%rbp), %r10      # F
    movq    40(%rbp), %r11      # C
    movq    48(%rbp), %rsi      # D
    movq    56(%rbp), %rdi      # G

    # Save pointers to callee-saved slots on stack
    subq    $64, %rsp
    movq    %r8, 0(%rsp)        # A
    movq    %r9, 8(%rsp)        # B
    movq    %r10, 16(%rsp)      # F
    movq    %r11, 24(%rsp)      # C
    movq    %rsi, 32(%rsp)      # D
    movq    %rdi, 40(%rsp)      # G
    movq    %rdx, 48(%rsp)      # E (original r9 was E, but we moved it)
    
    # Restore E pointer from original r9
    # We lost r9, but we saved E originally in r9 before overwriting.
    # Actually r9 was E, and we overwrote it. Need to recover.
    # E was passed in r9. We'll store it on stack first.
    # Move E to a safe place before overwriting r9.
    # Let's redo:
    
    # At entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack: rbp+16=A, rbp+24=B, rbp+32=F, rbp+40=C, rbp+48=D, rbp+56=G
    
    # We need to save E from r9 before using r9 for other things.
    # Already saved ni,r12; nj,r13; nk,r14; nl,r15; nm,rbx
    
    # Save E, A, B, F, C, D, G on stack
    # Since we already pushed and moved rsp, let's use a cleaner approach.
    
    # Restart with clean approach:
    # We'll use rbp frame and store all needed pointers there.
    # We already did some setup, let's rewrite from the start.

    # At this point we have:
    # r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm
    # We pushed 6 regs, movq %rsp,%rbp.
    # Let's use proper stack slots.
    
    # Stack layout:
    # rbp+16 = A (original)
    # rbp+24 = B
    # rbp+32 = F
    # rbp+40 = C
    # rbp+48 = D
    # rbp+56 = G
    
    # E was in r9. Save it on stack:
    movq    %r9, -8(%rbp)       # E
    
    # Load all pointers into registers
    movq    16(%rbp), %r8       # A
    movq    24(%rbp), %r9       # B
    movq    32(%rbp), %r10      # F
    movq    40(%rbp), %r11      # C
    movq    48(%rbp), %rcx      # D
    movq    56(%rbp), %rdx      # G
    movq    -8(%rbp), %rsi      # E

    # Save these pointers in callee-saved registers
    # We have r8,r9,r10,r11,rcx,rdx as caller-saved, need to preserve them.
    # Save to stack slots:
    subq    $64, %rsp
    movq    %r8, 0(%rsp)        # A
    movq    %r9, 8(%rsp)        # B
    movq    %r10, 16(%rsp)      # F
    movq    %r11, 24(%rsp)      # C
    movq    %rcx, 32(%rsp)      # D
    movq    %rdx, 40(%rsp)      # G
    movq    %rsi, 48(%rsp)      # E

    # Now compute E = A*B
    # r12=ni, r13=nj, r14=nk
    
    # Zero E (ni*nj doubles)
    movq    %r12, %rax
    imulq   %r13, %rax
    testq   %rax, %rax
    jz      .L_zero_E_done
    movq    48(%rsp), %rdi      # E base
    xorps   %xmm0, %xmm0
.L_zero_E_loop:
    movupd  %xmm0, (%rdi)
    addq    $16, %rdi
    decq    %rax
    jnz     .L_zero_E_loop
.L_zero_E_done:

    # Matrix multiply E = A*B
    # for i in 0..ni-1
    #   for k in 0..nk-1
    #     a = A[i*nk+k]
    #     for j in 0..nj-1 with SSE (2 doubles)
    #       E[i*nj+j] += a * B[k*nj+j]
    
    movq    $0, %r8             # i = 0
.L_E_i_loop:
    # Compute pointers for this i
    movq    0(%rsp), %rax       # A base
    movq    %r8, %rcx
    imulq   %r14, %rcx          # i*nk
    shlq    $3, %rcx
    addq    %rcx, %rax          # &A[i][0]

    movq    48(%rsp), %rdx      # E base
    movq    %r8, %rcx
    imulq   %r13, %rcx          # i*nj
    shlq    $3, %rcx
    addq    %rcx, %rdx          # &E[i][0]

    movq    $0, %r9             # k = 0
.L_E_k_loop:
    # Load a = A[i*nk+k] scalar
    movq    %r8, %r10
    imulq   %r14, %r10
    addq    %r9, %r10
    shlq    $3, %r10
    movq    0(%rsp), %r11       # A
    movsd   (%r11,%r10), %xmm0  # xmm0 = a

    # Broadcast a to 2 doubles
    unpcklpd %xmm0, %xmm0

    # B row: &B[k][0]
    movq    8(%rsp), %r10       # B
    movq    %r9, %r11
    imulq   %r13, %r11
    shlq    $3, %r11
    addq    %r11, %r10          # &B[k][0]

    # Inner j loop with SSE processing 2 at a time
    movq    $0, %r11            # j = 0
    # Use rcx for j limit
    movq    %r13, %rcx          # nj
    shrq    $1, %rcx            # nj/2 pairs
    shlq    $1, %rcx            # number of elements processed in pairs
    
.L_E_j_loop_pair:
    cmpq    %rcx, %r11
    jge     .L_E_j_scalar_start
    
    # Load B[k][j], B[k][j+1]
    movupd  (%r10,%r11,8), %xmm1   # 2 doubles

    # multiply by a
    mulpd   %xmm0, %xmm1

    # Add to E[i][j], E[i][j+1]
    movupd  (%rdx,%r11,8), %xmm2
    addpd   %xmm1, %xmm2
    movupd  %xmm2, (%rdx,%r11,8)

    addq    $2, %r11
    jmp     .L_E_j_loop_pair

.L_E_j_scalar_start:
    # Handle remaining elements (if nj odd)
    cmpq    %r13, %r11
    jge     .L_E_k_done
.L_E_j_scalar:
    # scalar: E[i*nj+j] += a * B[k*nj+j]
    movsd   (%r10,%r11,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rdx,%r11,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx,%r11,8)
    addq    $1, %r11
    cmpq    %r13, %r11
    jl      .L_E_j_scalar

.L_E_k_done:
    incq    %r9
    cmpq    %r14, %r9
    jl      .L_E_k_loop

    incq    %r8
    cmpq    %r12, %r8
    jl      .L_E_i_loop

    # Now compute F = C*D
    # r13=nj, r15=nl, rbx=nm
    # C is nj x nm, D is nm x nl, F is nj x nl

    # Zero F (nj*nl doubles)
    movq    %r13, %rax
    imulq   %r15, %rax
    testq   %rax, %rax
    jz      .L_zero_F_done
    movq    16(%rsp), %rdi      # F base
    xorps   %xmm0, %xmm0
.L_zero_F_loop:
    movupd  %xmm0, (%rdi)
    addq    $16, %rdi
    decq    %rax
    jnz     .L_zero_F_loop
.L_zero_F_done:

    # Matrix multiply F = C*D
    # for i in 0..nj-1
    #   for k in 0..nm-1
    #     c = C[i*nm+k]
    #     for j in 0..nl-1 with SSE (2 doubles)
    #       F[i*nl+j] += c * D[k*nl+j]

    movq    $0, %r8             # i = 0
.L_F_i_loop:
    # Compute pointers for this i
    movq    24(%rsp), %rax      # C base
    movq    %r8, %rcx
    imulq   %rbx, %rcx          # i*nm
    shlq    $3, %rcx
    addq    %rcx, %rax          # &C[i][0]

    movq    16(%rsp), %rdx      # F base
    movq    %r8, %rcx
    imulq   %r15, %rcx          # i*nl
    shlq    $3, %rcx
    addq    %rcx, %rdx          # &F[i][0]

    movq    $0, %r9             # k = 0
.L_F_k_loop:
    # Load c = C[i*nm+k] scalar
    movq    %r8, %r10
    imulq   %rbx, %r10
    addq    %r9, %r10
    shlq    $3, %r10
    movq    24(%rsp), %r11      # C
    movsd   (%r11,%r10), %xmm0  # xmm0 = c

    # Broadcast c to 2 doubles
    unpcklpd %xmm0, %xmm0

    # D row: &D[k][0]
    movq    32(%rsp), %r10      # D
    movq    %r9, %r11
    imulq   %r15, %r11
    shlq    $3, %r11
    addq    %r11, %r10          # &D[k][0]

    # Inner j loop with SSE processing 2 at a time
    movq    $0, %r11            # j = 0
    movq    %r15, %rcx          # nl
    shrq    $1, %rcx
    shlq    $1, %rcx

.L_F_j_loop_pair:
    cmpq    %rcx, %r11
    jge     .L_F_j_scalar_start
    
    movupd  (%r10,%r11,8), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  (%rdx,%r11,8), %xmm2
    addpd   %xmm1, %xmm2
    movupd  %xmm2, (%rdx,%r11,8)

    addq    $2, %r11
    jmp     .L_F_j_loop_pair

.L_F_j_scalar_start:
    cmpq    %r15, %r11
    jge     .L_F_k_done
.L_F_j_scalar:
    movsd   (%r10,%r11,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rdx,%r11,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx,%r11,8)
    addq    $1, %r11
    cmpq    %r15, %r11
    jl      .L_F_j_scalar

.L_F_k_done:
    incq    %r9
    cmpq    %rbx, %r9
    jl      .L_F_k_loop

    incq    %r8
    cmpq    %r13, %r8
    jl      .L_F_i_loop

    # Now compute G = E*F
    # r12=ni, r13=nj, r15=nl
    # E is ni x nj, F is nj x nl, G is ni x nl

    # Zero G (ni*nl doubles)
    movq    %r12, %rax
    imulq   %r15, %rax
    testq   %rax, %rax
    jz      .L_zero_G_done
    movq    40(%rsp), %rdi      # G base
    xorps   %xmm0, %xmm0
.L_zero_G_loop:
    movupd  %xmm0, (%rdi)
    addq    $16, %rdi
    decq    %rax
    jnz     .L_zero_G_loop
.L_zero_G_done:

    # Matrix multiply G = E*F
    # for i in 0..ni-1
    #   for k in 0..nj-1
    #     e = E[i*nj+k]
    #     for j in 0..nl-1 with SSE (2 doubles)
    #       G[i*nl+j] += e * F[k*nl+j]

    movq    $0, %r8             # i = 0
.L_G_i_loop:
    # Compute pointers for this i
    movq    48(%rsp), %rax      # E base
    movq    %r8, %rcx
    imulq   %r13, %rcx          # i*nj
    shlq    $3, %rcx
    addq    %rcx, %rax          # &E[i][0]

    movq    40(%rsp), %rdx      # G base
    movq    %r8, %rcx
    imulq   %r15, %rcx          # i*nl
    shlq    $3, %rcx
    addq    %rcx, %rdx          # &G[i][0]

    movq    $0, %r9             # k = 0
.L_G_k_loop:
    # Load e = E[i*nj+k] scalar
    movq    %r8, %r10
    imulq   %r13, %r10
    addq    %r9, %r10
    shlq    $3, %r10
    movq    48(%rsp), %r11      # E
    movsd   (%r11,%r10), %xmm0  # xmm0 = e

    # Broadcast e to 2 doubles
    unpcklpd %xmm0, %xmm0

    # F row: &F[k][0]
    movq    16(%rsp), %r10      # F
    movq    %r9, %r11
    imulq   %r15, %r11
    shlq    $3, %r11
    addq    %r11, %r10          # &F[k][0]

    # Inner j loop with SSE processing 2 at a time
    movq    $0, %r11            # j = 0
    movq    %r15, %rcx          # nl
    shrq    $1, %rcx
    shlq    $1, %rcx

.L_G_j_loop_pair:
    cmpq    %rcx, %r11
    jge     .L_G_j_scalar_start
    
    movupd  (%r10,%r11,8), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  (%rdx,%r11,8), %xmm2
    addpd   %xmm1, %xmm2
    movupd  %xmm2, (%rdx,%r11,8)

    addq    $2, %r11
    jmp     .L_G_j_loop_pair

.L_G_j_scalar_start:
    cmpq    %r15, %r11
    jge     .L_G_k_done
.L_G_j_scalar:
    movsd   (%r10,%r11,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rdx,%r11,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx,%r11,8)
    addq    $1, %r11
    cmpq    %r15, %r11
    jl      .L_G_j_scalar

.L_G_k_done:
    incq    %r9
    cmpq    %r13, %r9
    jl      .L_G_k_loop

    incq    %r8
    cmpq    %r12, %r8
    jl      .L_G_i_loop

    # Restore stack and registers
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size mm3, .-mm3
