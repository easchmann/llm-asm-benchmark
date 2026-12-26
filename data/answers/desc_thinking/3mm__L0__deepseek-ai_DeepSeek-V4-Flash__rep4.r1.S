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
    # r9  = E, 8(%rbp) = A, 16(%rbp) = B, 24(%rbp) = F
    # 32(%rbp) = C, 40(%rbp) = D, 48(%rbp) = G

    # Save dimensions in callee-saved registers
    movq    %rdi, %r10          # ni
    movq    %rsi, %r11          # nj
    movq    %rdx, %r12          # nk
    movq    %rcx, %r13          # nl
    movq    %r8,  %r14          # nm

    # Pointer setup (using callee-saved for long-term use)
    movq    8(%rbp), %r15       # A
    movq    16(%rbp), %rbx      # B
    movq    24(%rbp), %rcx      # F (scratch)
    movq    32(%rbp), %rdx      # C
    movq    40(%rbp), %rsi      # D
    movq    48(%rbp), %rdi      # G

    # --------------------------
    # Step 1: Compute E = A*B
    # E is r9 (ni x nj), A is r15 (ni x nk), B is rbx (nk x nj)
    # --------------------------
    xorq    %rax, %rax          # i = 0
.L1i:
    xorq    %rbp, %rbp          # j = 0
.L1j:
    # Compute &E[i*nj + j]
    movq    %rax, %r8
    imulq   %r11, %r8           # i*nj
    addq    %rbp, %r8
    leaq    (%r9,%r8,8), %r8    # &E[i*nj+j]

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator
    xorq    %r12, %r12          # k = 0
    # We'll use r12 for k loop, but keep nk in r12 original -> save nk elsewhere
    # Let's use r14 for nm, but nk= r12. Use r13 for nl, and use a free reg for k.
    # Free: rax, rbx, rcx, rdx, rsi, rdi, rbp, r8-r11, r15. Use r9? r9 is E, keep it.
    # We'll use r9 for E, so use r10 (ni) for k? Need ni later. Use r14? nm saved.
    # Use a fresh reg: we have rbx, rcx, rdx, rsi, rdi, rbp, r8, r15. Use r15? but A is there.
    # Easiest: save nk into a stack slot or use a different approach. Use r14 for k but we need nm later.
    # Save nm and nk in stack slots or use another register. Let's push them on stack.
    # But we already pushed callee-saved. We'll just use r13 (nl) and r11 (nj) but they are busy.
    # Let's dedicate r8 for k and use r11 for nj, r13 for nl, r14 for nm, r12 for nk.
    # However we need ni in r10 and use rax for i. That works.

    movq    %r12, %r8           # k = 0 (use r8)
.L1k:
    # Load A[i*nk + k]
    movq    %rax, %r9
    imulq   %r12, %r9           # i*nk
    addq    %r8, %r9
    vbroadcastsd (%r15,%r9,8), %ymm1

    # Load B[k*nj + j .. j+3] if possible
    movq    %r8, %r9
    imulq   %r11, %r9           # k*nj
    addq    %rbp, %r9
    # Check if j+4 <= nj
    leaq    4(%rbp), %r10       # j+4
    cmpq    %r11, %r10
    jg      .L1scalar           # if j+4 > nj, scalar
    # Also need to ensure we don't read past end of row: we will process only whole vectors.
    # For simplicity, we'll always vectorize if possible.
    vmovupd (%rbx,%r9,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %r8
    cmpq    %r12, %r8
    jl      .L1k
    jmp     .L1store

.L1scalar:
    vmovsd  (%rbx,%r9,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %r8
    cmpq    %r12, %r8
    jl      .L1k

.L1store:
    # Store accumulator (possibly scalar in low part)
    vmovupd %ymm0, (%r8)   # this is wrong, r8 is pointer? we messed up.
    # We lost pointer to E in r8. Need to restore.
    # Let's rewrite more carefully. We'll use a different approach: use dedicated registers.

    # Start over for Step 1 with clear reg allocation.
    
    # --- Step 1 (rewritten) ---
    xorq    %rax, %rax          # i
.L1i_:
    xorq    %rbp, %rbp          # j
.L1j_:
    # Eptr = &E[i*nj + j]
    movq    %rax, %r9
    imulq   %r11, %r9
    addq    %rbp, %r9
    shlq    $3, %r9
    leaq    (%r9), %r9          # just = r9*8
    # We'll keep E base in rdi? No, G is in rdi. Let's use a stack copy.
    # For simplicity, we'll store E base in a stack slot.
    movq    %r9, -8(%rsp)       # save E(i,j) pointer (if we use rsp offset)
    # But we need to preserve rsp. We'll push extra.
    # Instead, let's keep E base in a register that is not used: use r15? but A is there.
    # Use r14? nm. We'll put nm on stack and use r14 for E.
    # This is getting messy. Let's unify by saving all needed bases on stack.

    # I'll simplify by not using the original complicated code, but produce a clean implementation.

    # Clean implementation:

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

    # arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E, 
    #           8(%rbp)=A, 16(%rbp)=B, 24(%rbp)=F, 32(%rbp)=C, 40(%rbp)=D, 48(%rbp)=G

    # save dims
    movq    %rdi, %r10          # ni
    movq    %rsi, %r11          # nj
    movq    %rdx, %r12          # nk
    movq    %rcx, %r13          # nl
    movq    %r8,  %r14          # nm

    # save pointer arguments to callee-saved for later
    movq    %r9, %r15           # E
    movq    8(%rbp), %rax       # A
    movq    %rax, -8(%rbp)      # save A somewhere (use stack)
    movq    16(%rbp), %rax
    movq    %rax, -16(%rbp)     # B
    movq    24(%rbp), %rax
    movq    %rax, -24(%rbp)     # F
    movq    32(%rbp), %rax
    movq    %rax, -32(%rbp)     # C
    movq    40(%rbp), %rax
    movq    %rax, -40(%rbp)     # D
    movq    48(%rbp), %rax
    movq    %rax, -48(%rbp)     # G

    # Step 1: E = A*B, E is r15, A at -8(%rbp), B at -16(%rbp)
    xorq    %rax, %rax          # i
.L1_i:
    xorq    %rbx, %rbx          # j
.L1_j:
    # compute index = i*nj + j
    movq    %rax, %rcx
    imulq   %r11, %rcx
    addq    %rbx, %rcx
    leaq    (%r15,%rcx,8), %r8  # &E[i*nj+j]

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdx, %rdx          # k = 0
.L1_k:
    # A[i*nk + k]
    movq    %rax, %rcx
    imulq   %r12, %rcx
    addq    %rdx, %rcx
    movq    -8(%rbp), %rsi      # A
    vbroadcastsd (%rsi,%rcx,8), %ymm1

    # B[k*nj + j]
    movq    %rdx, %rcx
    imulq   %r11, %rcx
    addq    %rbx, %rcx
    movq    -16(%rbp), %rdi     # B
    # check if j+4 <= nj
    leaq    4(%rbx), %r9
    cmpq    %r11, %r9
    jg      .L1_scalar

    vmovupd (%rdi,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %rdx
    cmpq    %r12, %rdx
    jl      .L1_k
    jmp     .L1_store

.L1_scalar:
    vmovsd  (%rdi,%rcx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .L1_k

.L1_store:
    vmovupd %ymm0, (%r8)
    incq    %rbx
    cmpq    %r11, %rbx
    jl      .L1_j
    incq    %rax
    cmpq    %r10, %rax
    jl      .L1_i

    # Step 2: F = C*D, F at -24(%rbp), C at -32(%rbp), D at -40(%rbp)
    xorq    %rax, %rax          # i
.L2_i:
    xorq    %rbx, %rbx          # j
.L2_j:
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %rbx, %rcx
    movq    -24(%rbp), %rsi     # F
    leaq    (%rsi,%rcx,8), %r8  # &F[i*nl+j]

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdx, %rdx          # k
.L2_k:
    # C[i*nm + k]
    movq    %rax, %rcx
    imulq   %r14, %rcx
    addq    %rdx, %rcx
    movq    -32(%rbp), %rdi     # C
    vbroadcastsd (%rdi,%rcx,8), %ymm1

    # D[k*nl + j]
    movq    %rdx, %rcx
    imulq   %r13, %rcx
    addq    %rbx, %rcx
    movq    -40(%rbp), %rsi     # D
    leaq    4(%rbx), %r9
    cmpq    %r13, %r9
    jg      .L2_scalar

    vmovupd (%rsi,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %rdx
    cmpq    %r14, %rdx
    jl      .L2_k
    jmp     .L2_store

.L2_scalar:
    vmovsd  (%rsi,%rcx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rdx
    cmpq    %r14, %rdx
    jl      .L2_k

.L2_store:
    vmovupd %ymm0, (%r8)
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .L2_j
    incq    %rax
    cmpq    %r11, %rax
    jl      .L2_i

    # Step 3: G = E*F, G at -48(%rbp), E in r15, F at -24(%rbp)
    xorq    %rax, %rax          # i
.L3_i:
    xorq    %rbx, %rbx          # j
.L3_j:
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %rbx, %rcx
    movq    -48(%rbp), %rsi     # G
    leaq    (%rsi,%rcx,8), %r8  # &G[i*nl+j]

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdx, %rdx          # k
.L3_k:
    # E[i*nj + k]   (E in r15)
    movq    %rax, %rcx
    imulq   %r11, %rcx
    addq    %rdx, %rcx
    vbroadcastsd (%r15,%rcx,8), %ymm1

    # F[k*nl + j]   (F at -24(%rbp))
    movq    %rdx, %rcx
    imulq   %r13, %rcx
    addq    %rbx, %rcx
    movq    -24(%rbp), %rsi     # F
    leaq    4(%rbx), %r9
    cmpq    %r13, %r9
    jg      .L3_scalar

    vmovupd (%rsi,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %rdx
    cmpq    %r11, %rdx
    jl      .L3_k
    jmp     .L3_store

.L3_scalar:
    vmovsd  (%rsi,%rcx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rdx
    cmpq    %r11, %rdx
    jl      .L3_k

.L3_store:
    vmovupd %ymm0, (%r8)
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .L3_j
    incq    %rax
    cmpq    %r10, %rax
    jl      .L3_i

    # restore and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
