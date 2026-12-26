    .text
    .globl mm2
    .type mm2, @function

mm2:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $48, %rsp

    # Move stack arguments to registers
    mov    16(%rbp), %r10        # B
    mov    24(%rbp), %r11        # C
    mov    32(%rbp), %rbx        # D

    # Save alpha and beta on stack
    vmovsd %xmm0, -8(%rbp)
    vmovsd %xmm1, -16(%rbp)

    # Save B, C pointers on stack to free up r10, r11
    mov    %r10, -24(%rbp)
    mov    %r11, -32(%rbp)

    # ---- Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j] ----
    xor    %r12, %r12            # i = 0
.Li_loop1:
    cmp    %rdi, %r12
    jge    .Ldone_phase1
    
    # Load A row pointer: r14 = A + i*nk*8
    mov    %r12, %rax
    imul   %rdx, %rax            # i*nk
    lea    (%r9,%rax,8), %r14    # ptr to A[i][0]
    
    xor    %r13, %r13            # j = 0
.Lj_loop1:
    cmp    %rsi, %r13
    jge    .Lnext_i1
    
    # compute tmp[i][j]
    # load B pointer from stack
    mov    -24(%rbp), %r10       # B
    xor    %r15, %r15            # k = 0
    vxorpd %xmm2, %xmm2, %xmm2   # sum = 0
.Lk_loop1:
    cmp    %rdx, %r15
    jge    .Lfinish_sum1
    vmovsd (%r14,%r15,8), %xmm0  # A[i][k]
    # B[k][j] = *(B + (k*nj + j)*8)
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
    # tmp[i][j] = *(tmp + (i*nj + j)*8)
    mov    %r12, %rax
    imul   %rsi, %rax
    add    %r13, %rax
    vmovsd %xmm0, (%r8,%rax,8)
    inc    %r13
    jmp    .Lj_loop1
.Lnext_i1:
    inc    %r12
    jmp    .Li_loop1
.Ldone_phase1:

    # ---- Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] ----
    xor    %r12, %r12            # i = 0
.Li_loop2:
    cmp    %rdi, %r12
    jge    .Ldone
    
    # Load tmp row pointer: r14 = tmp + i*nj*8
    mov    %r12, %rax
    imul   %rsi, %rax            # i*nj
    lea    (%r8,%rax,8), %r14    # ptr to tmp[i][0]
    
    xor    %r13, %r13            # j = 0
.Lj_loop2:
    cmp    %rcx, %r13
    jge    .Lnext_i2
    
    # compute D[i][j]
    # load C pointer from stack
    mov    -32(%rbp), %r11       # C
    xor    %r15, %r15            # k = 0
    vxorpd %xmm2, %xmm2, %xmm2   # sum = 0
.Lk_loop2:
    cmp    %rsi, %r15
    jge    .Lfinish_sum2
    vmovsd (%r14,%r15,8), %xmm0  # tmp[i][k]
    # C[k][j] = *(C + (k*nl + j)*8)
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

    add    $48, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size mm2, .-mm2
