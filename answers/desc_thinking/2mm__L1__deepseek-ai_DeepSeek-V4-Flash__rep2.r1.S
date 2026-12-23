    .text
    .globl mm2
    .type mm2, @function

# Function arguments:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# xmm0 = alpha
# xmm1 = beta
# r8  = tmp (ni x nj)
# r9  = A   (ni x nk)
# stack: B (nk x nj), C (nj x nl), D (ni x nl)

mm2:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $24, %rsp             # space for locals and alignment

    # Move stack arguments to registers
    mov    16(%rbp), %r10        # B
    mov    24(%rbp), %r11        # C
    mov    32(%rbp), %rbx        # D

    # Save alpha and beta on stack (8 bytes each)
    vmovsd %xmm0, -8(%rbp)
    vmovsd %xmm1, -16(%rbp)

    # ---- Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j] ----
    xor    %r12, %r12            # i = 0
.Li_loop:
    cmp    %rdi, %r12
    jge    .Ldone_phase1
    xor    %r13, %r13            # j = 0
.Lj_loop1:
    cmp    %rsi, %r13
    jge    .Lnext_i1
    # compute tmp[i][j]
    # row i of A: r9 + i*nk*8
    # col j of B: r10 + j*8 (since B[k][j] at k*nj + j)
    mov    %r12, %rax
    imul   %rdx, %rax            # i*nk
    lea    (%r9,%rax,8), %r14    # ptr to A[i][0]
    xor    %r15, %r15            # k = 0
    vxorpd %xmm2, %xmm2, %xmm2   # sum = 0
.Lk_loop1:
    cmp    %rdx, %r15
    jge    .Lfinish_sum1
    vmovsd (%r14,%r15,8), %xmm0  # A[i][k]
    # B[k][j] = *(r10 + (k*nj + j)*8)
    mov    %r15, %rax
    imul   %rsi, %rax
    add    %r13, %rax
    vmovsd (%r10,%rax,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    inc    %r15
    jmp    .Lk_loop1
.Lfinish_sum1:
    vmovsd -8(%rbp), %xmm0       # alpha
    vmulsd %xmm2, %xmm0, %xmm0   # alpha * sum
    # tmp[i][j] = *(r8 + (i*nj + j)*8)
    mov    %r12, %rax
    imul   %rsi, %rax
    add    %r13, %rax
    vmovsd %xmm0, (%r8,%rax,8)
    inc    %r13
    jmp    .Lj_loop1
.Lnext_i1:
    inc    %r12
    jmp    .Li_loop
.Ldone_phase1:

    # ---- Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] ----
    xor    %r12, %r12            # i = 0
.Li_loop2:
    cmp    %rdi, %r12
    jge    .Ldone
    xor    %r13, %r13            # j = 0
.Lj_loop2:
    cmp    %rcx, %r13
    jge    .Lnext_i2
    # compute D[i][j]
    # row i of tmp: r8 + i*nj*8
    # col j of C: r11 + j*8   (C is nj x nl, C[k][j] at k*nl + j)
    mov    %r12, %rax
    imul   %rsi, %rax            # i*nj
    lea    (%r8,%rax,8), %r14    # ptr to tmp[i][0]
    xor    %r15, %r15            # k = 0
    vxorpd %xmm2, %xmm2, %xmm2   # sum = 0
.Lk_loop2:
    cmp    %rsi, %r15
    jge    .Lfinish_sum2
    vmovsd (%r14,%r15,8), %xmm0  # tmp[i][k]
    # C[k][j] = *(r11 + (k*nl + j)*8)
    mov    %r15, %rax
    imul   %rcx, %rax
    add    %r13, %rax
    vmovsd (%r11,%rax,8), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    inc    %r15
    jmp    .Lk_loop2
.Lfinish_sum2:
    # D[i][j] = *(rbx + (i*nl + j)*8)
    mov    %r12, %rax
    imul   %rcx, %rax
    add    %r13, %rax
    vmovsd (%rbx,%rax,8), %xmm0  # D[i][j]
    vmovsd -16(%rbp), %xmm1      # beta
    vmulsd %xmm1, %xmm0, %xmm0   # beta * D
    vaddsd %xmm2, %xmm0, %xmm0   # + sum
    vmovsd %xmm0, (%rbx,%rax,8)
    inc    %r13
    jmp    .Lj_loop2
.Lnext_i2:
    inc    %r12
    jmp    .Li_loop2
.Ldone:

    add    $24, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size mm2, .-mm2
