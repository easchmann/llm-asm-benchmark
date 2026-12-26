.section .text
.global mm3
.type mm3, @function
mm3:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments (after 48 bytes of saved registers) */
    /* A=56(%rsp), B=64(%rsp), F=72(%rsp), C=80(%rsp), D=88(%rsp), G=96(%rsp) */

    /* ------------------------------------------------------------
     * 1) E = A * B   (ni x nk) * (nk x nj) -> ni x nj
     * p = ni (rdi), r = nk (rdx), q = nj (rsi)
     * base_X = E (r9), base_Y = A, base_Z = B
     * ------------------------------------------------------------ */
    movq    56(%rsp), %r14        # base_Y = A
    movq    64(%rsp), %r12        # base_Z = B
    movq    %r9, %r13             # base_X = E
    movq    %rsi, %r10            # q = nj
    andq    $-4, %r10             # r10 = q4 = q & -4
    xorq    %rbx, %rbx            # i = 0

.L1_outer:
    cmpq    %rdi, %rbx            # p = ni
    jge     .L1_outer_end

    /* Zero row i of X (E) */
    vxorpd  %ymm0, %ymm0, %ymm0   # zero vector
    xorq    %rax, %rax            # j = 0
.L1_zero_vec:
    cmpq    %r10, %rax
    jge     .L1_zero_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1_zero_vec
.L1_zero_scalar:
    cmpq    %rsi, %rax            # q = nj
    jge     .L1_zero_done
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .L1_zero_scalar
.L1_zero_done:

    /* Inner loop over k */
    movq    %r12, %r15            # r15 = base_Z (B)
    xorq    %rbp, %rbp            # k = 0
.L1_inner:
    cmpq    %rdx, %rbp            # r = nk
    jge     .L1_inner_end

    /* Broadcast Y[i][k] = A[i][k] */
    vbroadcastsd (%r14,%rbp,8), %ymm0

    /* Vector loop over j */
    xorq    %rax, %rax
.L1_vec:
    cmpq    %r10, %rax
    jge     .L1_scalar
    vmovupd (%r15,%rax,8), %ymm1      # Z[k][j..j+3]
    vmovupd (%r13,%rax,8), %ymm2      # X[i][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1_vec

.L1_scalar:
    cmpq    %rsi, %rax            # q = nj
    jge     .L1_scalar_end
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .L1_scalar
.L1_scalar_end:

    /* Advance r15 to next row of Z (B) */
    leaq    (%r15,%rsi,8), %r15   # r15 += 8 * q (q in rsi)
    addq    $1, %rbp
    jmp     .L1_inner
.L1_inner_end:

    /* Advance row pointers for X and Y */
    leaq    (%r13,%rsi,8), %r13   # r13 += 8 * q
    leaq    (%r14,%rdx,8), %r14   # r14 += 8 * r (r in rdx)
    addq    $1, %rbx
    jmp     .L1_outer
.L1_outer_end:

    /* ------------------------------------------------------------
     * 2) F = C * D   (nj x nm) * (nm x nl) -> nj x nl
     * p = nj (rsi), r = nm (r8), q = nl (rcx)
     * base_X = F, base_Y = C, base_Z = D
     * ------------------------------------------------------------ */
    movq    72(%rsp), %r13        # base_X = F
    movq    80(%rsp), %r14        # base_Y = C
    movq    88(%rsp), %r12        # base_Z = D
    movq    %rcx, %r10            # q = nl
    andq    $-4, %r10             # r10 = q4
    xorq    %rbx, %rbx            # i = 0

.L2_outer:
    cmpq    %rsi, %rbx            # p = nj
    jge     .L2_outer_end

    /* Zero row i of X (F) */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.L2_zero_vec:
    cmpq    %r10, %rax
    jge     .L2_zero_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L2_zero_vec
.L2_zero_scalar:
    cmpq    %rcx, %rax            # q = nl
    jge     .L2_zero_done
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .L2_zero_scalar
.L2_zero_done:

    /* Inner loop over k */
    movq    %r12, %r15            # r15 = base_Z (D)
    xorq    %rbp, %rbp            # k = 0
.L2_inner:
    cmpq    %r8, %rbp             # r = nm
    jge     .L2_inner_end

    vbroadcastsd (%r14,%rbp,8), %ymm0

    xorq    %rax, %rax
.L2_vec:
    cmpq    %r10, %rax
    jge     .L2_scalar
    vmovupd (%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L2_vec

.L2_scalar:
    cmpq    %rcx, %rax            # q = nl
    jge     .L2_scalar_end
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .L2_scalar
.L2_scalar_end:

    leaq    (%r15,%rcx,8), %r15   # r15 += 8 * q (q in rcx)
    addq    $1, %rbp
    jmp     .L2_inner
.L2_inner_end:

    leaq    (%r13,%rcx,8), %r13   # r13 += 8 * q
    leaq    (%r14,%r8,8), %r14    # r14 += 8 * r (r in r8)
    addq    $1, %rbx
    jmp     .L2_outer
.L2_outer_end:

    /* ------------------------------------------------------------
     * 3) G = E * F   (ni x nj) * (nj x nl) -> ni x nl
     * p = ni (rdi), r = nj (rsi), q = nl (rcx)
     * base_X = G, base_Y = E (r9), base_Z = F (72(%rsp))
     * ------------------------------------------------------------ */
    movq    96(%rsp), %r13        # base_X = G
    movq    %r9, %r14             # base_Y = E
    movq    72(%rsp), %r12        # base_Z = F
    movq    %rcx, %r10            # q = nl
    andq    $-4, %r10             # r10 = q4
    xorq    %rbx, %rbx            # i = 0

.L3_outer:
    cmpq    %rdi, %rbx            # p = ni
    jge     .L3_outer_end

    /* Zero row i of X (G) */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.L3_zero_vec:
    cmpq    %r10, %rax
    jge     .L3_zero_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L3_zero_vec
.L3_zero_scalar:
    cmpq    %rcx, %rax            # q = nl
    jge     .L3_zero_done
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .L3_zero_scalar
.L3_zero_done:

    /* Inner loop over k */
    movq    %r12, %r15            # r15 = base_Z (F)
    xorq    %rbp, %rbp            # k = 0
.L3_inner:
    cmpq    %rsi, %rbp            # r = nj
    jge     .L3_inner_end

    vbroadcastsd (%r14,%rbp,8), %ymm0

    xorq    %rax, %rax
.L3_vec:
    cmpq    %r10, %rax
    jge     .L3_scalar
    vmovupd (%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L3_vec

.L3_scalar:
    cmpq    %rcx, %rax            # q = nl
    jge     .L3_scalar_end
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .L3_scalar
.L3_scalar_end:

    leaq    (%r15,%rcx,8), %r15   # r15 += 8 * q (q in rcx)
    addq    $1, %rbp
    jmp     .L3_inner
.L3_inner_end:

    leaq    (%r13,%rcx,8), %r13   # r13 += 8 * q
    leaq    (%r14,%rsi,8), %r14   # r14 += 8 * r (r in rsi)
    addq    $1, %rbx
    jmp     .L3_outer
.L3_outer_end:

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    vzeroupper
    ret
.size mm3, .-mm3
