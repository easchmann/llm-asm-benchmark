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
    #   %r8  = alpha
    #   %r9  = beta
    #   (%rsp+8)  = tmp
    #   (%rsp+16) = A
    #   (%rsp+24) = B
    #   (%rsp+32) = C
    #   (%rsp+40) = D
    #
    # Steps:
    # 1. tmp = alpha * (A * B)   where A is ni x nk, B is nk x nj, tmp is ni x nj
    # 2. D = beta * D + tmp * C  where tmp is ni x nj, C is nj x nl, D is ni x nl

mm2:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    subq    $32, %rsp

    # Save arguments
    movq    %rdi, %r15      # ni
    movq    %rsi, %r14      # nj
    movq    %rdx, %r13      # nk
    movq    %rcx, %r12      # nl

    # Load pointer arguments from stack
    movq    8(%rsp+32), %rbx    # tmp
    movq    16(%rsp+32), %r10   # A
    movq    24(%rsp+32), %r11   # B
    # C is at 32(%rsp+32) = 64(%rsp)
    # D is at 40(%rsp+32) = 72(%rsp)
    # We'll load C and D later when needed.

    # Load alpha and beta into XMM registers
    # alpha is in %r8, beta in %r9 - but they are passed in XMM registers per SysV
    # Actually, for 64-bit doubles, SysV passes them in XMM0 and XMM1
    # Let me reconsider: the first 6 integer args are in rdi, rsi, rdx, rcx, r8, r9
    # The next args (which are pointers to doubles) would be in xmm0, xmm1, etc.
    # Wait, alpha and beta are doubles, so they should be in xmm0 and xmm1.
    # Let me re-examine: ni, nj, nk, nl are long (integers), then alpha, beta are doubles.
    # Per SysV: integer/pointer args go in RDI, RSI, RDX, RCX, R8, R9 (up to 6)
    # Then XMM0, XMM1, ... for FP values
    # So: RDI=ni, RSI=nj, RDX=nk, RCX=nl, R8=alpha? No wait.
    # Actually the order is: ni(RDI), nj(RSI), nk(RDX), nl(RCX), alpha(XMM0), beta(XMM1),
    # then tmp(R8), A(R9), B(%RSP+8), C(%RSP+16), D(%RSP+24)
    # Hmm, but the problem says the signature has alpha and beta as doubles in the middle.
    # Let me re-read: void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, double *tmp, const double *A, const double *B, const double *C, double *D)
    # So 4 integers, 2 doubles, 5 pointers = 11 args total.
    # SysV: RDI, RSI, RDX, RCX, R8, R9 for first 6 integer/pointer args
    # XMM0, XMM1, XMM2, XMM3 for next 4 FP args
    # Then stack for remaining
    #
    # ni -> RDI
    # nj -> RSI
    # nk -> RDX
    # nl -> RCX
    # alpha -> XMM0
    # beta -> XMM1
    # tmp -> R8
    # A -> R9
    # B -> [%RSP+8]
    # C -> [%RSP+16]
    # D -> [%RSP+24]

    # Let me redo this with correct argument mapping
    # Restore: I need to re-load with correct mapping
    
    # Actually let me redo the whole thing carefully.
    
    # At entry:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %xmm0 = alpha
    # %xmm1 = beta
    # %r8 = tmp
    # %r9 = A
    # (%rsp+8) = B
    # (%rsp+16) = C
    # (%rsp+24) = D

    # But I already pushed 8 registers and subtracted 32 from rsp.
    # So original rsp is at (%rsp+32+8) = (%rsp+40)? No.
    # I pushed 8 qwords (64 bytes) and then subq $32, %rsp.
    # So original %rsp is at current %rsp + 32 + 64 = current %rsp + 96? 
    # Wait: push decrements rsp by 8 each time. 8 pushes = 64 bytes.
    # Then subq $32, %rsp.
    # So original_rsp = current_rsp + 32 + 64 = current_rsp + 96.
    # Original (%rsp+8) = current_rsp + 96 + 8 = current_rsp + 104 = B
    # Original (%rsp+16) = current_rsp + 112 = C
    # Original (%rsp+24) = current_rsp + 120 = D

    # Let me restart more carefully. I'll use a clean approach.

    # Actually, let me just redo this from scratch in my head and write it cleanly.

    # I'll use the following register assignments:
    # After prologue:
    # %r15 = ni
    # %r14 = nj  
    # %r13 = nk
    # %r12 = nl
    # %rbx = tmp
    # %r10 = A
    # %r11 = B
    # C and D pointers loaded from stack
    # %xmm0 = alpha (save to memory since we'll use xmm regs for computation)
    # %xmm1 = beta (save to memory)

    # For now, let me just write it cleanly. I'll undo what I did and restart the function body.

    # Actually I've already done the pushes and subq. Let me just continue correctly.
    # The original arguments on the stack are now at offsets from the new rsp.
    # 8 pushes = 64 bytes, plus subq 32 = 96 bytes from original rsp.
    # So orig_rsp = rsp + 96
    # B is at orig_rsp + 8 = rsp + 104
    # C is at orig_rsp + 16 = rsp + 112
    # D is at orig_rsp + 24 = rsp + 120

    # But wait, I already did movq 8(%rsp+32), %rbx etc. which was wrong.
    # Let me just overwrite and do it right.

    # Redo argument loading:
    movq    %rdi, %r15      # ni
    movq    %rsi, %r14      # nj
    movq    %rdx, %r13      # nk
    movq    %rcx, %r12      # nl
    movq    %r8, %rbx       # tmp
    movq    %r9, %r10       # A
    movq    104(%rsp), %r11 # B  (orig_rsp + 8 = rsp + 96 + 8 = rsp + 104)
    movq    112(%rsp), %r11 # C  -- wait I'm using r11 for both
    # Let me use different registers. I have r11 free? No, I pushed r11.
    # Let me use %r12 for C... no r12 is nl.
    # Let me use a different approach. I'll store C and D in memory.

    # Let me use:
    # %r15 = ni
    # %r14 = nj
    # %r13 = nk
    # %r12 = nl
    # %rbx = tmp
    # %r10 = A
    # %r11 = B
    # C and D: I'll load them into the stack-local area

    movq    104(%rsp), %r11 # B
    # C = 112(%rsp), D = 120(%rsp)
    # I'll store C and D pointers in my 32-byte local area
    movq    112(%rsp), 8(%rsp)   # local_C
    movq    120(%rsp), 16(%rsp)  # local_D

    # Save alpha and beta to local memory
    movsd   %xmm0, 24(%rsp)     # local_alpha
    movsd   %xmm1, 8(%rsp-16)   # Hmm, let me be more careful with local space
    # I have 32 bytes of local space: rsp to rsp+31
    # Let me use:
    # 0(%rsp)  = local_C
    # 8(%rsp)  = local_D
    # 16(%rsp) = local_alpha (8 bytes)
    # 24(%rsp) = local_beta (8 bytes)
    # That's 32 bytes total. 

    movq    112(%rsp), 0(%rsp)   # local_C
    movq    120(%rsp), 8(%rsp)   # local_D
    movsd   %xmm0, 16(%rsp)      # local_alpha
    movsd   %xmm1, 24(%rsp)      # local_beta

    # Now: %r15=ni, %r14=nj, %r13=nk, %r12=nl, %rbx=tmp, %r10=A, %r11=B
    # 0(%rsp)=C, 8(%rsp)=D, 16(%rsp)=alpha, 24(%rsp)=beta

    # ============================================================
    # Step 1: tmp = alpha * (A * B)
    # A is ni x nk, B is nk x nj, tmp is ni x nj
    # For each i in 0..ni-1, j in 0..nj-1:
    #   tmp[i][j] = alpha * sum(k=0..nk-1) A[i][k] * B[k][j]
    # ============================================================

    # i loop: i = 0 to ni-1
    movq    $0, %rcx
.Li_loop_start_1:
    # j loop: j = 0 to nj-1
    movq    $0, %rdx
    .Lj_loop_start_1:
        # Compute dot product of A[i,:] and B[:,j]
        # sum = 0
        xorpd %xmm0, %xmm0
        # k loop
        movq    $0, %r8
        .Lk_loop_1:
            # A[i][k] = A[i*nk + k] = A + i*nk + k
            # B[k][j] = B[k*nj + j]
            movq    %r15, %r9
            imulq   %r13, %r9       # r9 = i * nk
            addq    %r8, %r9        # r9 = i*nk + k
            addq    %r10, %r9       # r9 = &A[i*nk+k]
            movsd   (%r9), %xmm1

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
        # Load alpha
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
        movq    $0, %rdx
        .Ll_loop_start_2:
            # sum = 0
            xorpd %xmm0, %xmm0
            # j loop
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
    addq    $32, %rsp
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
