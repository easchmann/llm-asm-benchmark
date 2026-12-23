# void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
#          const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G)
#
# System V x86-64:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
#   stack: 8=A, 16=B, 24=F, 32=C, 40=D, 48=G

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

    # After pushing 6 registers, rsp has advanced by 48.
    # Original stack offsets: A=8, B=16, F=24, C=32, D=40, G=48
    # New offsets:
    #   A = 8  + 48 = 56(%rsp)
    #   B = 16 + 48 = 64(%rsp)
    #   F = 24 + 48 = 72(%rsp)
    #   C = 32 + 48 = 80(%rsp)
    #   D = 40 + 48 = 88(%rsp)
    #   G = 48 + 48 = 96(%rsp)

    # Sizes in: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E

    # =========================================================================
    # Product 1: E = A * B   (ni x nj = ni x nk * nk x nj)
    # =========================================================================
    movq    %rsi, %r14          # r14 = cols (nj)
    movq    %rdi, %r13          # r13 = rows (ni)
    movq    %rdx, %r15          # r15 = inner (nk)

    vxorpd  %ymm0, %ymm0, %ymm0

    movq    $0, %rax            # rax = i
L_p1_row:
    cmpq    %r13, %rax
    jge     L_p1_row_done

    # rbp = &E[i][0]
    movq    %rax, %rdi
    imulq   %r14, %rdi
    leaq    (%r9, %rdi, 8), %rbp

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
    movq    %rax, %rdi
    imulq   %r15, %rdi
    leaq    56(%rsp, %rdi, 8), %r12   # r12 = &A[i][0]

    movq    $0, %rbx            # rbx = k
L_p1_k:
    cmpq    %r15, %rbx
    jge     L_p1_row_next

    # y = A[i][k]
    leaq    (%r12, %rbx, 8), %rax
    vbroadcastsd (%rax), %ymm1

    # Z row = &B[k][0]
    movq    %rbx, %rdx
    imulq   %r14, %rdx          # rdx = k * nj
    leaq    64(%rsp, %rdx, 8), %r10   # r10 = &B[k][0]

    # Vector accumulate: X = rbp, Z = r10
    # Number of vector iterations = (nj / 4) * 4 elements processed
    movq    %r14, %r11
    andq    $-4, %r11           # r11 = cols & -4 (number of elements to process in vector)
    movq    %r11, %r12
    shrq    $2, %r12            # r12 = vector iterations count

L_p1_kvec:
    testq   %r12, %r12
    jle     L_p1_kscal
    vmovupd (%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbp), %ymm2, %ymm2
    vmovupd %ymm2, (%rbp)
    addq    $32, %rbp
    addq    $32, %r10
    subq    $1, %r12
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
    addq    $1, %rbx
    jmp     L_p1_k

L_p1_row_next:
    addq    $1, %rax
    cmpq    %r13, %rax
    jge     L_p1_row_done
    jmp     L_p1_row

L_p1_row_done:

    # =========================================================================
    # Product 2: F = C * D   (nj x nl = nj x nm * nm x nl)
    # =========================================================================
    movq    %rsi, %r13          # r13 = rows (nj)
    movq    %rcx, %r14          # r14 = cols (nl)
    movq    %r8,  %r15          # r15 = inner (nm)

    vxorpd  %ymm0, %ymm0, %ymm0

    movq    $0, %rax            # rax = i
L_p2_row:
    cmpq    %r13, %rax
    jge     L_p2_row_done

    # rbp = &F[i][0]
    movq    %rax, %rdi
    imulq   %r14, %rdi
    leaq    72(%rsp, %rdi, 8), %rbp   # F is at 72(%rsp)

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
    movq    %rax, %rdi
    imulq   %r15, %rdi
    leaq    80(%rsp, %rdi, 8), %r12  # C is at 80(%rsp)

    movq    $0, %rbx            # rbx = k
L_p2_k:
    cmpq    %r15, %rbx
    jge     L_p2_row_next2

    # y = C[i][k]
    leaq    (%r12, %rbx, 8), %rax
    vbroadcastsd (%rax), %ymm1

    # Z row = &D[k][0]
    movq    %rbx, %rdx
    imulq   %r14, %rdx
    leaq    88(%rsp, %rdx, 8), %r10  # D is at 88(%rsp)

    # Vector accumulate
    movq    %r14, %r11
    andq    $-4, %r11
    movq    %r11, %r12
    shrq    $2, %r12

L_p2_kvec:
    testq   %r12, %r12
    jle     L_p2_kscal
    vmovupd (%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbp), %ymm2, %ymm2
    vmovupd %ymm2, (%rbp)
    addq    $32, %rbp
    addq    $32, %r10
    subq    $1, %r12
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
    addq    $1, %rbx
    jmp     L_p2_k

L_p2_row_next2:
    addq    $1, %rax
    cmpq    %r13, %rax
    jge     L_p2_row_done
    jmp     L_p2_row

L_p2_row_done:

    # =========================================================================
    # Product 3: G = E * F   (ni x nl = ni x nj * nj x nl)
    # =========================================================================
    movq    %rdi, %r13          # r13 = rows (ni)
    movq    %rcx, %r14          # r14 = cols (nl)
    movq    %rsi, %r15          # r15 = inner (nj)

    vxorpd  %ymm0, %ymm0, %ymm0

    movq    $0, %rax            # rax = i
L_p3_row:
    cmpq    %r13, %rax
    jge     L_p3_row_done

    # rbp = &G[i][0]
    movq    %rax, %rdi
    imulq   %r14, %rdi
    leaq    96(%rsp, %rdi, 8), %rbp   # G is at 96(%rsp)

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
    movq    %rax, %rdi
    imulq   %r15, %rdi
    leaq    (%r9, %rdi, 8), %r12     # E is in r9

    movq    $0, %rbx            # rbx = k
L_p3_k:
    cmpq    %r15, %rbx
    jge     L_p3_row_next3

    # y = E[i][k]
    leaq    (%r12, %rbx, 8), %rax
    vbroadcastsd (%rax), %ymm1

    # Z row = &F[k][0]
    movq    %rbx, %rdx
    imulq   %r14, %rdx
    leaq    72(%rsp, %rdx, 8), %r10   # F is at 72(%rsp)

    # Vector accumulate
    movq    %r14, %r11
    andq    $-4, %r11
    movq    %r11, %r12
    shrq    $2, %r12

L_p3_kvec:
    testq   %r12, %r12
    jle     L_p3_kscal
    vmovupd (%r10), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbp), %ymm2, %ymm2
    vmovupd %ymm2, (%rbp)
    addq    $32, %rbp
    addq    $32, %r10
    subq    $1, %r12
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
    addq    $1, %rbx
    jmp     L_p3_k

L_p3_row_next3:
    addq    $1, %rax
    cmpq    %r13, %rax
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
