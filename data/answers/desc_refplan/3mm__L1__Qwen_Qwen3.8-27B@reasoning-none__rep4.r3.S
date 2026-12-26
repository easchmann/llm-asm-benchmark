# void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
#          const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# System V x86-64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
#   8(%rsp)  = A
#   16(%rsp) = B
#   24(%rsp) = F
#   32(%rsp) = C
#   40(%rsp) = D
#   48(%rsp) = G
#
# We use the following callee-saved registers:
#   rbx  - row index i
#   rbp  - pointer to current row of output X (or temporary)
#   r12  - pointer to row of Y (left operand)
#   r13  - number of rows (p)
#   r14  - number of columns (q)
#   r15  - inner dimension (r)
#   rax  - column index j or temporary
#   r10  - pointer to row of Z (right operand)
#   r11  - temporary counter

    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # After pushing 6 registers (48 bytes), stack offsets are:
    #   A  = 56(%rsp)
    #   B  = 64(%rsp)
    #   F  = 72(%rsp)
    #   C  = 80(%rsp)
    #   D  = 88(%rsp)
    #   G  = 96(%rsp)

    # Sizes in: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

    # =========================================================================
    # Product 1: E = A * B   (ni x nj = ni x nk * nk x nj)
    # p = ni, q = nj, r = nk
    # =========================================================================
    movq    %rdi, %r13          # r13 = rows (ni)
    movq    %rsi, %r14          # r14 = cols (nj)
    movq    %rdx, %r15          # r15 = inner (nk)

    vxorpd  %ymm0, %ymm0, %ymm0

    movq    $0, %rbx            # rbx = i
L_p1_row:
    cmpq    %r13, %rbx
    jge     L_p1_row_done

    # rbp = &E[i][0]
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%r9, %rax, 8), %rbp

    # Zero row i of E
    movq    %r14, %r11          # r11 = remaining cols to zero
    leaq    (%rbp), %r12        # r12 = ptr
L_p1_zloop:
    testq   %r11, %r11
    jle     L_p1_zloop_done
    cmpq    $4, %r11
    jl      L_p1_zscalar
    vmovapd %ymm0, (%r12)
    addq    $32, %r12
    subq    $4, %r11
    jmp     L_p1_zloop
L_p1_zscalar:
    testq   %r11, %r11
    jle     L_p1_zloop_done
    vmovsd  %xmm0, (%r12)
    addq    $8, %r12
    subq    $1, %r11
    jmp     L_p1_zloop
L_p1_zloop_done:

    # row_Y = &A[i][0]
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    56(%rsp, %rax, 8), %r12   # r12 = &A[i][0]

    movq    $0, %rax            # rax = k
L_p1_k:
    cmpq    %r15, %rax
    jge     L_p1_row_next

    # y = A[i][k]
    leaq    (%r12, %rax, 8), %rdi
    vbroadcastsd (%rdi), %ymm1

    # Z row = &B[k][0]
    movq    %rax, %rdx
    imulq   %r14, %rdx
    leaq    64(%rsp, %rdx, 8), %r10   # r10 = &B[k][0]

    # Vector accumulate: X = rbp, Z = r10
    # Number of vector iterations = (nj / 4)
    movq    %r14, %r11
    shrq    $2, %r11            # r11 = vector iterations count

    # Save rbp to restore after vector loop
    movq    %rbp, %r15          # temporarily store rbp (we'll reuse r15 carefully)
    # Actually, let's use a different approach. Save rbp on stack? No, we have limited registers.
    # Let me restructure: use r15 as a temp for the original rbp value is risky since r15 holds nk.
    # Better: don't clobber rbp. We need to advance rbp and r10 together.
    # Let me save rbp in a stack slot or use a different register.
    # Actually, I can just save rbp by computing offsets differently.
    # Alternative: save the original rbp pointer and restore it after the k-loop.
    
    # Let me use the approach where we don't modify rbp across k iterations.
    # Instead, for each k, we process the entire row.
    # But the current structure modifies rbp inside the vector loop.
    # Let me fix this by saving and restoring rbp.

    # Save rbp
    pushq   %rbp
    # r15 currently holds nk, so we can't use it easily. Let me use r11 for the count and a stack slot for rbp.

    # Actually, let me restructure the inner loop to not clobber rbp permanently.
    # I'll save rbp, do the vector work, then restore rbp.

L_p1_kvec:
    testq   %r11, %r11
    jle     L_p1_kscal
    vmovupd (%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbp), %ymm2, %ymm2
    vmovupd %ymm2, (%rbp)
    addq    $32, %rbp
    addq    $32, %r10
    subq    $1, %r11
    jmp     L_p1_kvec
L_p1_kscal:
    # Scalar tail: remaining = cols % 4
    movq    %r14, %r11
    andq    $3, %r11
L_p1_kscal2:
    testq   %r11, %r11
    jle     L_p1_k_done
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rbp), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbp)
    addq    $8, %rbp
    addq    $8, %r10
    subq    $1, %r11
    jmp     L_p1_kscal2
L_p1_k_done:
    popq    %rbp
    addq    $1, %rax
    jmp     L_p1_k

L_p1_row_next:
    addq    $1, %rbx
    cmpq    %r13, %rbx
    jge     L_p1_row_done
    jmp     L_p1_row

L_p1_row_done:

    # =========================================================================
    # Product 2: F = C * D   (nj x nl = nj x nm * nm x nl)
    # p = nj, q = nl, r = nm
    # =========================================================================
    movq    %rsi, %r13          # r13 = rows (nj)
    movq    %rcx, %r14          # r14 = cols (nl)
    movq    %r8,  %r15          # r15 = inner (nm)

    vxorpd  %ymm0, %ymm0, %ymm0

    movq    $0, %rbx            # rbx = i
L_p2_row:
    cmpq    %r13, %rbx
    jge     L_p2_row_done

    # rbp = &F[i][0]
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    72(%rsp, %rax, 8), %rbp   # F is at 72(%rsp)

    # Zero row i of F
    movq    %r14, %r11
    leaq    (%rbp), %r12
L_p2_zloop:
    testq   %r11, %r11
    jle     L_p2_zloop_done
    cmpq    $4, %r11
    jl      L_p2_zscalar
    vmovapd %ymm0, (%r12)
    addq    $32, %r12
    subq    $4, %r11
    jmp     L_p2_zloop
L_p2_zscalar:
    testq   %r11, %r11
    jle     L_p2_zloop_done
    vmovsd  %xmm0, (%r12)
    addq    $8, %r12
    subq    $1, %r11
    jmp     L_p2_zloop
L_p2_zloop_done:

    # row_Y = &C[i][0]
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    80(%rsp, %rax, 8), %r12  # C is at 80(%rsp)

    movq    $0, %rax            # rax = k
L_p2_k:
    cmpq    %r15, %rax
    jge     L_p2_row_next2

    # y = C[i][k]
    leaq    (%r12, %rax, 8), %rdi
    vbroadcastsd (%rdi), %ymm1

    # Z row = &D[k][0]
    movq    %rax, %rdx
    imulq   %r14, %rdx
    leaq    88(%rsp, %rdx, 8), %r10  # D is at 88(%rsp)

    # Vector accumulate
    movq    %r14, %r11
    shrq    $2, %r11

    pushq   %rbp
L_p2_kvec:
    testq   %r11, %r11
    jle     L_p2_kscal
    vmovupd (%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbp), %ymm2, %ymm2
    vmovupd %ymm2, (%rbp)
    addq    $32, %rbp
    addq    $32, %r10
    subq    $1, %r11
    jmp     L_p2_kvec
L_p2_kscal:
    movq    %r14, %r11
    andq    $3, %r11
L_p2_kscal2:
    testq   %r11, %r11
    jle     L_p2_k_done2
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rbp), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbp)
    addq    $8, %rbp
    addq    $8, %r10
    subq    $1, %r11
    jmp     L_p2_kscal2
L_p2_k_done2:
    popq    %rbp
    addq    $1, %rax
    jmp     L_p2_k

L_p2_row_next2:
    addq    $1, %rbx
    cmpq    %r13, %rbx
    jge     L_p2_row_done
    jmp     L_p2_row

L_p2_row_done:

    # =========================================================================
    # Product 3: G = E * F   (ni x nl = ni x nj * nj x nl)
    # p = ni, q = nl, r = nj
    # =========================================================================
    movq    %rdi, %r13          # r13 = rows (ni)
    movq    %rcx, %r14          # r14 = cols (nl)
    movq    %rsi, %r15          # r15 = inner (nj)

    vxorpd  %ymm0, %ymm0, %ymm0

    movq    $0, %rbx            # rbx = i
L_p3_row:
    cmpq    %r13, %rbx
    jge     L_p3_row_done

    # rbp = &G[i][0]
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    96(%rsp, %rax, 8), %rbp   # G is at 96(%rsp)

    # Zero row i of G
    movq    %r14, %r11
    leaq    (%rbp), %r12
L_p3_zloop:
    testq   %r11, %r11
    jle     L_p3_zloop_done
    cmpq    $4, %r11
    jl      L_p3_zscalar
    vmovapd %ymm0, (%r12)
    addq    $32, %r12
    subq    $4, %r11
    jmp     L_p3_zloop
L_p3_zscalar:
    testq   %r11, %r11
    jle     L_p3_zloop_done
    vmovsd  %xmm0, (%r12)
    addq    $8, %r12
    subq    $1, %r11
    jmp     L_p3_zloop
L_p3_zloop_done:

    # row_Y = &E[i][0]
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r9, %rax, 8), %r12     # E is in r9

    movq    $0, %rax            # rax = k
L_p3_k:
    cmpq    %r15, %rax
    jge     L_p3_row_next3

    # y = E[i][k]
    leaq    (%r12, %rax, 8), %rdi
    vbroadcastsd (%rdi), %ymm1

    # Z row = &F[k][0]
    movq    %rax, %rdx
    imulq   %r14, %rdx
    leaq    72(%rsp, %rdx, 8), %r10   # F is at 72(%rsp)

    # Vector accumulate
    movq    %r14, %r11
    shrq    $2, %r11

    pushq   %rbp
L_p3_kvec:
    testq   %r11, %r11
    jle     L_p3_kscal
    vmovupd (%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbp), %ymm2, %ymm2
    vmovupd %ymm2, (%rbp)
    addq    $32, %rbp
    addq    $32, %r10
    subq    $1, %r11
    jmp     L_p3_kvec
L_p3_kscal:
    movq    %r14, %r11
    andq    $3, %r11
L_p3_kscal2:
    testq   %r11, %r11
    jle     L_p3_k_done3
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rbp), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbp)
    addq    $8, %rbp
    addq    $8, %r10
    subq    $1, %r11
    jmp     L_p3_kscal2
L_p3_k_done3:
    popq    %rbp
    addq    $1, %rax
    jmp     L_p3_k

L_p3_row_next3:
    addq    $1, %rbx
    cmpq    %r13, %rbx
    jge     L_p3_row_done
    jmp     L_p3_row

L_p3_row_done:

    vzeroupper
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size mm3, .-mm3
