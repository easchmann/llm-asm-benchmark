    .text
    .globl  mm2
    .type   mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp       # alignment/scratch: use -8(%rbp)

    # Parameters:
    #   rdi=ni, rsi=nj, rdx=nk, rcx=nl
    #   xmm0=alpha, xmm1=beta
    #   r8=tmp, r9=A
    #   16(%rbp)=B, 24(%rbp)=C, 32(%rbp)=D

    # Save regs to callee-saved GPRs
    movq    %rdi, %rbx          # rbx = ni
    movq    %rsi, %r12          # r12 = nj
    movq    %rdx, %r13          # r13 = nk
    movq    %rcx, %r14          # r14 = nl

    # Save alpha/beta in XMM scratch (we don't call anything, so safe)
    vmovapd %xmm0, %xmm13       # xmm13 = alpha
    vmovapd %xmm1, %xmm14       # xmm14 = beta

    # Scratch slots (use the 8 bytes at -8(%rbp), plus we can also use
    # area below saved regs only if we reserved more. Let's just use registers.)

    # === PART 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ===
    # We'll iterate i, j, k.
    # For each (i,j), sum over k: A[i][k] * B[k][j]
    # A[i][k] is at A + (i*nk + k)*8
    # B[k][j] is at B + (k*nj + j)*8

    xorq    %rdi, %rdi          # i = 0
.L_i1:
    cmpq    %rbx, %rdi          # i < ni
    jge     .L_i1_end

    # A row base = A + i*nk*8
    movq    %rdi, %rax
    imulq   %r13, %rax          # i*nk
    leaq    (%r9,%rax,8), %rcx  # rcx = &A[i][0]  (r9=A base)

    # Save A row pointer in rcx for reuse... wait, we need it in the j loop
    # Let's save it to -8(%rbp)
    movq    %rcx, -8(%rbp)

    xorq    %rsi, %rsi          # j = 0
.L_j1:
    cmpq    %r12, %rsi          # j < nj
    jge     .L_j1_end

    # tmp[i][j] = tmp + (i*nj + j)*8
    movq    %rdi, %rax
    imulq   %r12, %rax          # i*nj
    addq    %rsi, %rax          # + j
    leaq    (%r8,%rax,8), %r15  # r15 = &tmp[i][j]  (r8=tmp base)

    # B col base = B + j*8
    movq    16(%rbp), %rdx      # B base
    leaq    (%rdx,%rsi,8), %r10 # r10 = &B[0][j]

    # dot product over k
    vxorpd  %xmm0, %xmm0, %xmm0 # acc = 0
    movq    -8(%rbp), %rax      # A row base
    movq    %r13, %rcx          # rcx = nk counter
    testq   %rcx, %rcx
    jz      .L_store1

.L_k1:
    vmovsd  (%rax), %xmm1       # A[i][k]
    vmulsd  (%r10), %xmm1, %xmm1 # * B[k][j]
    vaddsd  %xmm1, %xmm0, %xmm0  # acc += ...
    addq    $8, %rax            # A[i][k+1]
    movq    %r12, %r11          # nj
    shlq    $3, %r11            # 8*nj
    addq    %r11, %r10          # &B[k+1][j]
    decq    %rcx
    jnz     .L_k1
.L_store1:
    vmulsd  %xmm13, %xmm0, %xmm0  # alpha * sum
    vmovsd  %xmm0, (%r15)       # tmp[i][j]

    incq    %rsi
    jmp     .L_j1
.L_j1_end:
    incq    %rdi
    jmp     .L_i1
.L_i1_end:

    # === PART 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] ===
    # D has nl columns, C has nl columns, nj rows (or rather: C is nj x nl)
    # tmp[i][k] at tmp + (i*nj + k)*8
    # C[k][j] at C + (k*nl + j)*8

    xorq    %rdi, %rdi          # i = 0
.L_i2:
    cmpq    %rbx, %rdi          # i < ni
    jge     .L_i2_end

    # tmp row base = tmp + i*nj*8
    movq    %rdi, %rax
    imulq   %r12, %rax          # i*nj
    leaq    (%r8,%rax,8), %r15  # r15 = &tmp[i][0]  (r8=tmp base)

    # D row base = D + i*nl*8
    movq    %rdi, %rax
    imulq   %r14, %rax          # i*nl
    movq    32(%rbp), %r10      # D base
    leaq    (%r10,%rax,8), %r10 # r10 = &D[i][0]

    xorq    %rsi, %rsi          # j = 0
.L_j2:
    cmpq    %r14, %rsi          # j < nl
    jge     .L_j2_end

    # C col base = C + j*8
    movq    24(%rbp), %rdx      # C base
    leaq    (%rdx,%rsi,8), %rdx # rdx = &C[0][j]

    # dot product over k=0..nj-1: tmp[i][k]*C[k][j]
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r15, %rax          # &tmp[i][0]
    movq    %r12, %rcx          # nj counter
    testq   %rcx, %rcx
    jz      .L_store2

.L_k2:
    vmovsd  (%rax), %xmm1       # tmp[i][k]
    vmulsd  (%rdx), %xmm1, %xmm1  # *C[k][j]
    vaddsd  %xmm1, %xmm0, %xmm0   # acc += ...
    addq    $8, %rax            # tmp[i][k+1]
    movq    %r14, %r11          # nl
    shlq    $3, %r11            # 8*nl
    addq    %r11, %rdx          # &C[k+1][j]
    decq    %rcx
    jnz     .L_k2
.L_store2:
    # D[i][j] = beta*D[i][j] + acc
    vmovsd  (%r10,%rsi,8), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1  # beta*D[i][j]
    vaddsd  %xmm0, %xmm1, %xmm1   # + acc
    vmovsd  %xmm1, (%r10,%rsi,8)

    incq    %rsi
    jmp     .L_j2
.L_j2_end:
    incq    %rdi
    jmp     .L_i2
.L_i2_end:

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
