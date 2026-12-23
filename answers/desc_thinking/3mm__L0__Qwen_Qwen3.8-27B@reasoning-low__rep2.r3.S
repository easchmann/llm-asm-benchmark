    .globl mm3
    .type mm3, @function
    .size mm3, .-mm3

mm3:
    pushq %rbp
    movq %rsp, %rbp
    subq $144, %rsp

    # Save parameters to stack
    movq %rdi, -8(%rbp)             # ni
    movq %rsi, -16(%rbp)            # nj
    movq %rdx, -24(%rbp)            # nk
    movq %rcx, -32(%rbp)            # nl
    movq %r8,  -40(%rbp)            # nm
    movq %r9,  -48(%rbp)            # E
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)            # A
    movq 24(%rbp), %rax
    movq %rax, -64(%rbp)            # B
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)            # F
    movq 40(%rbp), %rax
    movq %rax, -80(%rbp)            # C
    movq 48(%rbp), %rax
    movq %rax, -88(%rbp)            # D
    movq 56(%rbp), %rax
    movq %rax, -96(%rbp)            # G

    # Save callee-saved registers
    movq %rbx, -104(%rbp)
    movq %r12, -112(%rbp)
    movq %r13, -120(%rbp)
    movq %r14, -128(%rbp)
    movq %r15, -136(%rbp)

    ############################################################
    # Phase 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    ############################################################
    xorq %rbx, %rbx
.p1_i:
    movq -8(%rbp), %rax
    cmpq %rax, %rbx
    jge .p1_done

    # r13 = &A[i][0]
    movq -56(%rbp), %r13
    movq -24(%rbp), %rax
    imulq %rbx, %rax
    leaq (%r13, %rax, 8), %r13

    # r12 = &E[i][0]
    movq -48(%rbp), %r12
    movq -16(%rbp), %rax
    imulq %rbx, %rax
    leaq (%r12, %rax, 8), %r12

    # r14 = B base
    movq -64(%rbp), %r14

    # r15 = nj * 8 (B row stride in bytes)
    movq -16(%rbp), %r15
    salq $3, %r15

    # Vectorized: 4 columns at a time
    xorq %rsi, %rsi
.p1_jv:
    movq -16(%rbp), %rax
    shrq $2, %rax
    cmpq %rsi, %rax
    jge .p1_jr

    # r8 = B + rsi*32 (column group start)
    movq %rsi, %rax
    imulq $32, %rax
    leaq (%r14, %rax), %r8

    movq %r13, %r9

    vpxorq %ymm0, %ymm0, %ymm0
    movq -24(%rbp), %r10
.p1_kv:
    vmovsd (%r9), %xmm1
    vmovupd (%r8), %ymm2
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $8, %r9
    addq %r15, %r8
    decq %r10
    jnz .p1_kv
.p1_kdv:
    # Store to E[i][rsi*4 .. rsi*4+3] = r12 + rsi*32
    movq %rsi, %rax
    imulq $32, %rax
    vmovupd %ymm0, (%r12, %rax)
    incq %rsi
    jmp .p1_jv

    # Scalar remainder: j goes from (nj/4)*4 to nj-1
.p1_jr:
    movq %rsi, %rax
    salq $2, %rax
    movq %rax, %rsi          # rsi = actual column index
    movq -16(%rbp), %rax
    cmpq %rax, %rsi
    jge .p1_ni

    leaq (%r14, %rsi, 8), %r8
    movq %r13, %r9

    vxorpd %xmm0, %xmm0, %xmm0
    movq -24(%rbp), %r10
.p1_kr:
    vmovsd (%r9), %xmm1
    vmovsd (%r8), %xmm2
    vmulpd %xmm2, %xmm1, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    addq $8, %r9
    addq %r15, %r8
    decq %r10
    jnz .p1_kr
.p1_kdr:
    vmovsd %xmm0, (%r12, %rsi, 8)
    incq %rsi
    jmp .p1_jr

.p1_ni:
    incq %rbx
    jmp .p1_i
.p1_done:

    ############################################################
    # Phase 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
    ############################################################
    xorq %rbx, %rbx
.p2_i:
    movq -16(%rbp), %rax
    cmpq %rax, %rbx
    jge .p2_done

    # r13 = &C[i][0]
    movq -80(%rbp), %r13
    movq -40(%rbp), %rax
    imulq %rbx, %rax
    leaq (%r13, %rax, 8), %r13

    # r12 = &F[i][0]
    movq -72(%rbp), %r12
    movq -32(%rbp), %rax
    imulq %rbx, %rax
    leaq (%r12, %rax, 8), %r12

    # r14 = D base
    movq -88(%rbp), %r14

    # r15 = nl * 8 (D row stride in bytes)
    movq -32(%rbp), %r15
    salq $3, %r15

    # Vectorized: 4 columns at a time
    xorq %rsi, %rsi
.p2_jv:
    movq -32(%rbp), %rax
    shrq $2, %rax
    cmpq %rsi, %rax
    jge .p2_jr

    # r8 = D + rsi*32
    movq %rsi, %rax
    imulq $32, %rax
    leaq (%r14, %rax), %r8

    movq %r13, %r9

    vpxorq %ymm0, %ymm0, %ymm0
    movq -40(%rbp), %r10
.p2_kv:
    vmovsd (%r9), %xmm1
    vmovupd (%r8), %ymm2
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $8, %r9
    addq %r15, %r8
    decq %r10
    jnz .p2_kv
.p2_kdv:
    movq %rsi, %rax
    imulq $32, %rax
    vmovupd %ymm0, (%r12, %rax)
    incq %rsi
    jmp .p2_jv

    # Scalar remainder
.p2_jr:
    movq %rsi, %rax
    salq $2, %rax
    movq %rax, %rsi
    movq -32(%rbp), %rax
    cmpq %rax, %rsi
    jge .p2_ni

    leaq (%r14, %rsi, 8), %r8
    movq %r13, %r9

    vxorpd %xmm0, %xmm0, %xmm0
    movq -40(%rbp), %r10
.p2_kr:
    vmovsd (%r9), %xmm1
    vmovsd (%r8), %xmm2
    vmulpd %xmm2, %xmm1, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    addq $8, %r9
    addq %r15, %r8
    decq %r10
    jnz .p2_kr
.p2_kdr:
    vmovsd %xmm0, (%r12, %rsi, 8)
    incq %rsi
    jmp .p2_jr

.p2_ni:
    incq %rbx
    jmp .p2_i
.p2_done:

    ############################################################
    # Phase 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    ############################################################
    xorq %rbx, %rbx
.p3_i:
    movq -8(%rbp), %rax
    cmpq %rax, %rbx
    jge .p3_done

    # r13 = &E[i][0]
    movq -48(%rbp), %r13
    movq -16(%rbp), %rax
    imulq %rbx, %rax
    leaq (%r13, %rax, 8), %r13

    # r12 = &G[i][0]
    movq -96(%rbp), %r12
    movq -32(%rbp), %rax
    imulq %rbx, %rax
    leaq (%r12, %rax, 8), %r12

    # r14 = F base
    movq -72(%rbp), %r14

    # r15 = nl * 8 (F row stride in bytes)
    movq -32(%rbp), %r15
    salq $3, %r15

    # Vectorized: 4 columns at a time
    xorq %rsi, %rsi
.p3_jv:
    movq -32(%rbp), %rax
    shrq $2, %rax
    cmpq %rsi, %rax
    jge .p3_jr

    # r8 = F + rsi*32
    movq %rsi, %rax
    imulq $32, %rax
    leaq (%r14, %rax), %r8

    movq %r13, %r9

    vpxorq %ymm0, %ymm0, %ymm0
    movq -16(%rbp), %r10
.p3_kv:
    vmovsd (%r9), %xmm1
    vmovupd (%r8), %ymm2
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $8, %r9
    addq %r15, %r8
    decq %r10
    jnz .p3_kv
.p3_kdv:
    movq %rsi, %rax
    imulq $32, %rax
    vmovupd %ymm0, (%r12, %rax)
    incq %rsi
    jmp .p3_jv

    # Scalar remainder
.p3_jr:
    movq %rsi, %rax
    salq $2, %rax
    movq %rax, %rsi
    movq -32(%rbp), %rax
    cmpq %rax, %rsi
    jge .p3_ni

    leaq (%r14, %rsi, 8), %r8
    movq %r13, %r9

    vxorpd %xmm0, %xmm0, %xmm0
    movq -16(%rbp), %r10
.p3_kr:
    vmovsd (%r9), %xmm1
    vmovsd (%r8), %xmm2
    vmulpd %xmm2, %xmm1, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    addq $8, %r9
    addq %r15, %r8
    decq %r10
    jnz .p3_kr
.p3_kdr:
    vmovsd %xmm0, (%r12, %rsi, 8)
    incq %rsi
    jmp .p3_jr

.p3_ni:
    incq %rbx
    jmp .p3_i
.p3_done:

    # Restore callee-saved registers and return
    vzeroupper
    movq -104(%rbp), %rbx
    movq -112(%rbp), %r12
    movq -120(%rbp), %r13
    movq -128(%rbp), %r14
    movq -136(%rbp), %r15
    leaveq
    ret
