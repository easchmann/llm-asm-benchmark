.globl mm2
.text

mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq 56(%rsp), %r10   # B
    movq 64(%rsp), %r11   # C
    movq 72(%rsp), %r12   # D

    vmovapd %xmm0, %xmm8   # alpha
    vmovapd %xmm1, %xmm9   # beta

    # Phase 1: tmp = alpha * A * B
    xorq %r15, %r15         # i = 0

.L1_outer:
    cmpq %rdi, %r15
    jge .L1_done

    # r13 = &tmp[i][0]
    movq %r15, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %r13

    # Zero row of tmp
    xorq %rax, %rax
    movq %rsi, %rcx
    movq %rsi, %r14
    andq $-4, %r14
.L1_zero_vec:
    cmpq %r14, %rax
    jge .L1_zero_scalar
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_zero_vec
.L1_zero_scalar:
    cmpq %rsi, %rax
    jge .L1_zero_done
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rax,8)
    incq %rax
    jmp .L1_zero_scalar
.L1_zero_done:

    # r14 = &A[i][0] = A + i*nk*8
    movq %r15, %rax
    imulq %rdx, %rax
    shlq $3, %rax
    leaq (%r9,%rax), %r14

    # k loop
    xorq %rbp, %rbp         # k = 0
.L1_k:
    cmpq %rdx, %rbp
    jge .L1_next_i

    # s = alpha * A[i][k]
    vmovsd (%r14,%rbp,8), %xmm0
    vmulsd %xmm8, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm2

    # tmp[i][j] += s * B[k][j]
    xorq %rax, %rax         # j = 0
.L1_j_vec:
    cmpq %r14, %rax
    jge .L1_j_scalar
    vmovupd (%r10,%rbp,8), %ymm4   # B[k][j..j+3]  (row stride = nj*8)
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_j_vec
.L1_j_scalar:
    cmpq %rsi, %rax
    jge .L1_k_done
    vmovsd (%r10,%rbp,8), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmovsd (%r13,%rax,8), %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp .L1_j_scalar
.L1_k_done:
    addq $8, %r10           # advance B row pointer by nj*8
    incq %rbp
    jmp .L1_k

.L1_next_i:
    # restore B to base
    movq 56(%rsp), %r10
    incq %r15
    jmp .L1_outer

.L1_done:

    # Phase 2: D = beta * D + tmp * C
    vbroadcastsd %xmm9, %ymm3   # beta

    xorq %r15, %r15         # i = 0
.L2_outer:
    cmpq %rdi, %r15
    jge .L2_done

    # r13 = &tmp[i][0]
    movq %r15, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %r13

    # r14 = &D[i][0] = D + i*nl*8
    movq %r15, %rax
    imulq %rcx, %rax
    shlq $3, %rax
    leaq (%r12,%rax), %r14

    # Scale D row by beta
    xorq %rax, %rax
    movq %rcx, %r9
    andq $-4, %r9
.L2_scale_vec:
    cmpq %r9, %rax
    jge .L2_scale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_scale_vec
.L2_scale_scalar:
    cmpq %rcx, %rax
    jge .L2_scale_done
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd %xmm9, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .L2_scale_scalar
.L2_scale_done:

    # Now tmp * C
    xorq %rbp, %rbp         # j = 0
.L2_j:
    cmpq %rsi, %rbp
    jge .L2_next_i

    # broadcast tmp[i][j]
    vmovsd (%r13,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm2

    # D[i][l] += tmp[i][j] * C[j][l]
    xorq %rax, %rax         # l = 0
    movq %rcx, %r9
    andq $-4, %r9
.L2_l_vec:
    cmpq %r9, %rax
    jge .L2_l_scalar
    vmovupd (%r11,%rbp,8), %ymm4   # C[j][l..l+3] (row stride = nl*8)
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_l_vec
.L2_l_scalar:
    cmpq %rcx, %rax
    jge .L2_j_done
    vmovsd (%r11,%rbp,8), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmovsd (%r14,%rax,8), %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .L2_l_scalar
.L2_j_done:
    addq $8, %r11           # advance C row pointer by nl*8
    incq %rbp
    jmp .L2_j

.L2_next_i:
    # restore C to base
    movq 64(%rsp), %r11
    incq %r15
    jmp .L2_outer

.L2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
