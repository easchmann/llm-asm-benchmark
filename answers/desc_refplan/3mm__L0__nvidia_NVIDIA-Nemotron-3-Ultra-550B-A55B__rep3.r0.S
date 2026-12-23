.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After pushes, stack arguments are at:
    # A: 56(%rsp), B: 64(%rsp), F: 72(%rsp), C: 80(%rsp), D: 88(%rsp), G: 96(%rsp)
    # Sizes remain in rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

    # ------------------------------------------------------------
    # Product 1: E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # p=ni (rdi), r=nk (rdx), q=nj (rsi)
    # X=E (r9), Y=A (56(%rsp)), Z=B (64(%rsp))
    # ------------------------------------------------------------
    movq    56(%rsp), %r14        # Y = A
    movq    64(%rsp), %r12        # Z = B
    movq    %r9, %r13             # X = E
    movq    %rsi, %r11            # r11 = q = nj (full)
    movq    %rsi, %r10
    andq    $-4, %r10             # r10 = q & -4 (vector width)
    xorq    %rbx, %rbx            # i = 0

.L_prod1_loop_i:
    # Zero row i of X (E)
    vxorpd  %ymm1, %ymm1, %ymm1
    testq   %r10, %r10
    jz      .L_prod1_zero_scalar
    xorq    %rax, %rax
.L_prod1_zero_vec:
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     .L_prod1_zero_vec
.L_prod1_zero_scalar:
    movq    %r10, %rax
    cmpq    %r11, %rax
    jge     .L_prod1_zero_done
.L_prod1_zero_scalar_loop:
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    cmpq    %r11, %rax
    jne     .L_prod1_zero_scalar_loop
.L_prod1_zero_done:

    # Inner loop over k (0..nk-1)
    movq    %r12, %r15            # r15 = Z (row 0 of B)
    xorq    %rbp, %rbp            # k = 0
.L_prod1_loop_k:
    # Broadcast Y[i][k] (A[i][k])
    vbroadcastsd (%r14,%rbp,8), %ymm0

    # Vector part: j = 0 .. r10-1 step 4
    testq   %r10, %r10
    jz      .L_prod1_scalar_tail
    xorq    %rax, %rax
.L_prod1_vec_loop:
    vmovupd (%r13,%rax,8), %ymm1          # load X[i][j]
    vmovupd (%r15,%rax,8), %ymm2          # load Z[k][j]
    vfmadd231pd %ymm0, %ymm2, %ymm1       # ymm1 += ymm0 * ymm2
    vmovupd %ymm1, (%r13,%rax,8)          # store X[i][j]
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     .L_prod1_vec_loop

.L_prod1_scalar_tail:
    # Scalar tail: j = r10 .. q-1
    movq    %r10, %rax
    cmpq    %r11, %rax
    jge     .L_prod1_scalar_done
.L_prod1_scalar_loop:
    vmovsd  (%r13,%rax,8), %xmm1          # load X[i][j]
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2   # xmm2 = Z[k][j] * ymm0[0]
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)          # store X[i][j]
    incq    %rax
    cmpq    %r11, %rax
    jne     .L_prod1_scalar_loop
.L_prod1_scalar_done:

    # Next row of Z
    leaq    (%r15,%r11,8), %r15           # r15 += 8*q
    incq    %rbp
    cmpq    %rdx, %rbp                    # rdx = nk
    jne     .L_prod1_loop_k

    # Next row of X and Y
    leaq    (%r13,%r11,8), %r13           # r13 += 8*q (next row of E)
    leaq    (%r14,%rdx,8), %r14           # r14 += 8*nk (next row of A)
    incq    %rbx
    cmpq    %rdi, %rbx                    # rdi = ni
    jne     .L_prod1_loop_i

    # ------------------------------------------------------------
    # Product 2: F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
    # p=nj (rsi), r=nm (r8), q=nl (rcx)
    # X=F (72(%rsp)), Y=C (80(%rsp)), Z=D (88(%rsp))
    # ------------------------------------------------------------
    movq    72(%rsp), %r13        # X = F
    movq    80(%rsp), %r14        # Y = C
    movq    88(%rsp), %r12        # Z = D
    movq    %rcx, %r11            # r11 = q = nl
    movq    %rcx, %r10
    andq    $-4, %r10             # r10 = q & -4
    xorq    %rbx, %rbx            # i = 0

.L_prod2_loop_i:
    vxorpd  %ymm1, %ymm1, %ymm1
    testq   %r10, %r10
    jz      .L_prod2_zero_scalar
    xorq    %rax, %rax
.L_prod2_zero_vec:
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     .L_prod2_zero_vec
.L_prod2_zero_scalar:
    movq    %r10, %rax
    cmpq    %r11, %rax
    jge     .L_prod2_zero_done
.L_prod2_zero_scalar_loop:
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    cmpq    %r11, %rax
    jne     .L_prod2_zero_scalar_loop
.L_prod2_zero_done:

    movq    %r12, %r15
    xorq    %rbp, %rbp
.L_prod2_loop_k:
    vbroadcastsd (%r14,%rbp,8), %ymm0

    testq   %r10, %r10
    jz      .L_prod2_scalar_tail
    xorq    %rax, %rax
.L_prod2_vec_loop:
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     .L_prod2_vec_loop

.L_prod2_scalar_tail:
    movq    %r10, %rax
    cmpq    %r11, %rax
    jge     .L_prod2_scalar_done
.L_prod2_scalar_loop:
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    cmpq    %r11, %rax
    jne     .L_prod2_scalar_loop
.L_prod2_scalar_done:

    leaq    (%r15,%r11,8), %r15
    incq    %rbp
    cmpq    %r8, %rbp             # r8 = nm
    jne     .L_prod2_loop_k

    leaq    (%r13,%r11,8), %r13   # next row of F
    leaq    (%r14,%r8,8), %r14    # next row of C (stride 8*nm)
    incq    %rbx
    cmpq    %rsi, %rbx            # rsi = nj
    jne     .L_prod2_loop_i

    # ------------------------------------------------------------
    # Product 3: G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
    # p=ni (rdi), r=nj (rsi), q=nl (rcx)
    # X=G (96(%rsp)), Y=E (r9), Z=F (72(%rsp))
    # ------------------------------------------------------------
    movq    96(%rsp), %r13        # X = G
    movq    %r9, %r14             # Y = E
    movq    72(%rsp), %r12        # Z = F
    movq    %rcx, %r11            # r11 = q = nl
    movq    %rcx, %r10
    andq    $-4, %r10
    xorq    %rbx, %rbx

.L_prod3_loop_i:
    vxorpd  %ymm1, %ymm1, %ymm1
    testq   %r10, %r10
    jz      .L_prod3_zero_scalar
    xorq    %rax, %rax
.L_prod3_zero_vec:
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     .L_prod3_zero_vec
.L_prod3_zero_scalar:
    movq    %r10, %rax
    cmpq    %r11, %rax
    jge     .L_prod3_zero_done
.L_prod3_zero_scalar_loop:
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    cmpq    %r11, %rax
    jne     .L_prod3_zero_scalar_loop
.L_prod3_zero_done:

    movq    %r12, %r15
    xorq    %rbp, %rbp
.L_prod3_loop_k:
    vbroadcastsd (%r14,%rbp,8), %ymm0

    testq   %r10, %r10
    jz      .L_prod3_scalar_tail
    xorq    %rax, %rax
.L_prod3_vec_loop:
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jne     .L_prod3_vec_loop

.L_prod3_scalar_tail:
    movq    %r10, %rax
    cmpq    %r11, %rax
    jge     .L_prod3_scalar_done
.L_prod3_scalar_loop:
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    cmpq    %r11, %rax
    jne     .L_prod3_scalar_loop
.L_prod3_scalar_done:

    leaq    (%r15,%r11,8), %r15
    incq    %rbp
    cmpq    %rsi, %rbp            # rsi = nj
    jne     .L_prod3_loop_k

    leaq    (%r13,%r11,8), %r13
    leaq    (%r14,%rsi,8), %r14   # next row of E (stride 8*nj)
    incq    %rbx
    cmpq    %rdi, %rbx            # rdi = ni
    jne     .L_prod3_loop_i

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
