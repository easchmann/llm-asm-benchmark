    .text
    .globl mm2
    .type mm2, @function
    .section .rodata
    .quad 1   # dummy to satisfy potential relocation (not really needed)

    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# System V x86-64 calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = nl
#   %xmm0 = alpha
#   %xmm1 = beta
#   %r8  = tmp
#   %r9  = A
#   (%rsp+8)  = B
#   (%rsp+16) = C
#   (%rsp+24) = D

mm2:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    subq    $64, %rsp

    # Save arguments
    movq    %rdi, %r15      # ni
    movq    %rsi, %r14      # nj
    movq    %rdx, %r13      # nk
    movq    %rcx, %r12      # nl
    movq    %r8,  %rbx      # tmp
    movq    %r9,  %r10      # A

    # Load B, C, D from stack
    # Original rsp was at current rsp + 64 (8 pushes * 8) + 64 (subq) = current rsp + 128
    # Wait: 8 pushes = 64 bytes, then subq $64 = another 64. So orig_rsp = rsp + 128
    # B at orig_rsp + 8 = rsp + 136
    # C at orig_rsp + 16 = rsp + 144
    # D at orig_rsp + 24 = rsp + 152

    movq    136(%rsp), %r11 # B
    movq    144(%rsp), %r12 # Wait, r12 is already nl. Let me use different regs.
    # I have r12 = nl already. Let me use a different register for C.
    # I pushed r11, so I can't use r11 after. Actually I did use r11 for B.
    # Let me save C and D to local memory instead.
    # Local area: rsp to rsp+63
    # Let me use:
    # 0(%rsp)  = C pointer
    # 8(%rsp)  = D pointer
    # 16(%rsp) = alpha
    # 24(%rsp) = beta

    movq    144(%rsp), 0(%rsp)   # local_C
    movq    152(%rsp), 8(%rsp)   # local_D
    movsd   %xmm0, 16(%rsp)      # local_alpha
    movsd   %xmm1, 24(%rsp)      # local_beta

    # Now:
    # %r15 = ni
    # %r14 = nj
    # %r13 = nk
    # %r12 = nl
    # %rbx = tmp
    # %r10 = A
    # %r11 = B
    # 0(%rsp) = C
    # 8(%rsp) = D
    # 16(%rsp) = alpha
    # 24(%rsp) = beta

    # ============================================================
    # Step 1: tmp = alpha * (A * B)
    # A is ni x nk, B is nk x nj, tmp is ni x nj
    # For each i in 0..ni-1, j in 0..nj-1:
    #   tmp[i][j] = alpha * sum(k=0..nk-1) A[i][k] * B[k][j]
    # ============================================================

    movq    $0, %rcx
.Li_loop_start_1:
    # Precompute i*nk for A and i*nj for tmp
    movq    %r15, %r8
    imulq   %r13, %r8       # r8 = i * nk
    movq    %r15, %r9
    imulq   %r14, %r9       # r9 = i * nj

    movq    $0, %rdx
    .Lj_loop_start_1:
        # Compute dot product of A[i,:] and B[:,j]
        # sum = 0
        xorpd %xmm0, %xmm0
        movq    $0, %r8
        .Lk_loop_1:
            # A[i][k] = A[i*nk + k]
            movq    %r15, %r9
            imulq   %r13, %r9       # r9 = i * nk
            addq    %r8, %r9        # r9 = i*nk + k
            addq    %r10, %r9       # r9 = &A[i*nk+k]
            movsd   (%r9), %xmm1

            # B[k][j] = B[k*nj + j]
            movq    %r8, %r9
            imulq   %r14, %r9       # r9 = k * nj
            addq    %rdx, %r9       # r9 = k*nj + j
            addq    %r11, %r9       # r9 = &B[k*nj+j]
            movsd   (%r9), %xmm2

            mulsd   %xmm2, %xmm1
            addsd   %xmm1, %xmm0

            incq    %r8
            cmpq    %r13, %r8
            jne     .Lk_loop_1

        # tmp[i][j] = alpha * sum
        movsd   16(%rsp), %xmm1
        mulsd   %xmm1, %xmm0

        # Store to tmp[i*nj + j]
        movq    %r15, %r9
        imulq   %r14, %r9       # r9 = i * nj
        addq    %rdx, %r9       # r9 = i*nj + j
        addq    %rbx, %r9       # r9 = &tmp[i*nj+j]
        movsd   %xmm0, (%r9)

        incq    %rdx
        cmpq    %r14, %rdx
        jne     .Lj_loop_start_1

    incq    %rcx
    cmpq    %r15, %rcx
    jne     .Li_loop_start_1

    # ============================================================
    # Step 2: D = beta * D + tmp * C
    # tmp is ni x nj, C is nj x nl, D is ni x nl
    # For each i in 0..ni-1, l in 0..nl-1:
    #   D[i][l] = beta * D[i][l] + sum(j=0..nj-1) tmp[i][j] * C[j][l]
    # ============================================================

    movq    $0, %rcx
    .Li_loop_start_2:
        # Precompute i*nj for tmp and i*nl for D
        movq    %r15, %r8
        imulq   %r14, %r8       # r8 = i * nj
        movq    %r15, %r9
        imulq   %r12, %r9       # r9 = i * nl

        movq    $0, %rdx
        .Ll_loop_start_2:
            # sum = 0
            xorpd %xmm0, %xmm0
            movq    $0, %r8
            .Lj_loop_2:
                # tmp[i][j] = tmp[i*nj + j]
                movq    %r15, %r9
                imulq   %r14, %r9       # r9 = i * nj
                addq    %r8, %r9        # r9 = i*nj + j
                addq    %rbx, %r9       # r9 = &tmp[i*nj+j]
                movsd   (%r9), %xmm1

                # C[j][l] = C[j*nl + l]
                movq    %r8, %r9
                imulq   %r12, %r9       # r9 = j * nl
                addq    %rdx, %r9       # r9 = j*nl + l
                movq    0(%rsp), %r10   # C pointer
                addq    %r10, %r9       # r9 = &C[j*nl+l]
                movsd   (%r9), %xmm2

                mulsd   %xmm2, %xmm1
                addsd   %xmm1, %xmm0

                incq    %r8
                cmpq    %r14, %r8
                jne     .Lj_loop_2

            # D[i][l] = beta * D[i][l] + sum
            # Load D[i][l]
            movq    %r15, %r9
            imulq   %r12, %r9       # r9 = i * nl
            addq    %rdx, %r9       # r9 = i*nl + l
            movq    8(%rsp), %r10   # D pointer
            addq    %r10, %r9       # r9 = &D[i*nl+l]
            movsd   (%r9), %xmm1

            # D[i][l] = beta * D[i][l] + sum
            movsd   24(%rsp), %xmm2 # beta
            mulsd   %xmm2, %xmm1
            addsd   %xmm0, %xmm1

            movsd   %xmm1, (%r9)

            incq    %rdx
            cmpq    %r12, %rdx
            jne     .Ll_loop_start_2

        incq    %rcx
        cmpq    %r15, %rcx
        jne     .Li_loop_start_2

    # Epilogue
    addq    $64, %rsp
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size mm2, .-mm2
