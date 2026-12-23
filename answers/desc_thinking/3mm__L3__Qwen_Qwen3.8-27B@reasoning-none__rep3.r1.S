    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $96, %rsp

    # Save sizes (original args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E)
    movq    %rdi, 48(%rsp)    # ni
    movq    %rsi, 56(%rsp)    # nj
    movq    %rdx, 64(%rsp)    # nk
    movq    %rcx, 72(%rsp)    # nl
    movq    %r8,  80(%rsp)    # nm
    movq    %r9,  88(%rsp)    # E

    # Load pointer args from stack (orig rsp = rsp + 144)
    # At this point rsp points to our frame base.
    # Original stack (before our pushes/subq) had:
    #   [orig_rsp+0]  = return address (not needed)
    #   [orig_rsp+8]  = A (7th arg, pushed by caller if >6 args)
    #   [orig_rsp+16] = B
    #   [orig_rsp+24] = F
    #   [orig_rsp+32] = C
    #   [orig_rsp+40] = D
    #   [orig_rsp+48] = G
    #
    # After push rbp, rbx, r12, r13, r14, r15 (6 pushes = 48 bytes)
    # and subq $96, rsp, the original rsp is at current rsp + 96 + 48 = current rsp + 144
    # So A is at 144+8 = 152(%rsp), B at 160(%rsp), etc.
    #
    # Wait, let me recount. In System V, arguments 7+ are on the stack.
    # Args 1-6: rdi, rsi, rdx, rcx, r8, r9
    # Args 7-13: stack[0], stack[8], ..., stack[48] relative to caller's RSP at call time.
    #
    # The caller's RSP at call time (before our function's prologue) is what we'll call orig_rsp.
    # A is at orig_rsp + 0
    # B is at orig_rsp + 8
    # F is at orig_rsp + 16
    # C is at orig_rsp + 24
    # D is at orig_rsp + 32
    # G is at orig_rsp + 40
    #
    # In our function, after pushq rbp, rbx, r12, r13, r14, r15 (6 pushes, 48 bytes)
    # and subq $96, rsp, our current rsp = orig_rsp - 48 - 96 = orig_rsp - 144.
    # So orig_rsp = current rsp + 144.
    #
    # A is at orig_rsp + 0 = current rsp + 144
    # B is at orig_rsp + 8 = current rsp + 152
    # F is at orig_rsp + 16 = current rsp + 160
    # C is at orig_rsp + 24 = current rsp + 168
    # D is at orig_rsp + 32 = current rsp + 176
    # G is at orig_rsp + 40 = current rsp + 184

    movq    144(%rsp), 0(%rsp)   # A
    movq    152(%rsp), 8(%rsp)   # B
    movq    160(%rsp), 16(%rsp)  # F
    movq    168(%rsp), 24(%rsp)  # C
    movq    176(%rsp), 32(%rsp)  # D
    movq    184(%rsp), 40(%rsp)  # G

    # Frame:
    #  0: A,  8: B, 16: F, 24: C, 32: D, 40: G
    # 48: ni, 56: nj, 64: nk, 72: nl, 80: nm, 88: E

    # ============ Phase 1: E = A * B ============
    # E[i*nj+j] = sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    # i: 0..ni-1, j: 0..nj-1, k: 0..nk-1

    movq    48(%rsp), %r12      # r12 = ni
    movq    56(%rsp), %r13      # r13 = nj
    movq    64(%rsp), %r14      # r14 = nk
    movq    88(%rsp), %r15      # r15 = E
    movq    0(%rsp),  %rax      # rax = A
    movq    8(%rsp),  %rcx      # rcx = B

    xorq    %rbx, %rbx          # i = 0 (rbx)
.L1_i:
    cmpq    %rbx, %r12
    jae     .L1_done
    # A_row = A + i*nk = rax + rbx*r14
    movq    %r14, %rdx
    imulq   %rbx, %rdx
    addq    %rax, %rdx          # rdx = &A[i][0]

    xorq    %r8, %r8            # j = 0 (r8)
.L1_j:
    cmpq    %r8, %r13
    jae     .L1_j_done
    # B_col_base = B + j = rcx + r8
    movq    %rcx, %r9
    addq    %r8, %r9            # r9 = &B[0][j]

    xorps   %xmm0, %xmm0        # acc = 0
    xorq    %r11, %r11          # k = 0 (r11)
.L1_k:
    cmpq    %r11, %r14
    jae     .L1_k_done
    # A_elem = rdx + r11*8
    movsd   0(%rdx, %r11, 8), %xmm1
    # B[k][j] = r9 + k*nj*8
    # Compute k*nj*8:
    movq    %r13, %rax
    imulq   %r11, %rax          # rax = k*nj
    leaq    0(,%rax,8), %rax   # rax = k*nj*8
    addq    %r9, %rax           # B[k][j] byte addr
    movsd   (%rax), %xmm2

    mulsd   %xmm2, %xmm0        # acc += A*B

    incq    %r11
    jmp     .L1_k
.L1_k_done:
    # Store E[i*nj + j]
    # E byte addr = r15 + 8*(i*nj + j)
    movq    %r13, %rax
    imulq   %rbx, %rax          # i*nj
    addq    %r8, %rax           # i*nj + j
    leaq    0(,%rax,8), %rax   # 8*(i*nj+j)
    addq    %r15, %rax          # E + 8*(i*nj+j)
    movsd   %xmm0, (%rax)

    incq    %r8
    jmp     .L1_j
.L1_j_done:
    incq    %rbx
    jmp     .L1_i
.L1_done:

    # ============ Phase 2: F = C * D ============
    # F[i*nl+j] = sum_{k=0}^{nm-1} C[i*nm+k] * D[k*nl+j]
    # i: 0..nj-1, j: 0..nl-1, k: 0..nm-1

    movq    56(%rsp), %r12      # r12 = nj (rows of C/F)
    movq    72(%rsp), %r13      # r13 = nl (cols of D/F)
    movq    80(%rsp), %r14      # r14 = nm (inner dim)
    movq    16(%rsp), %r15      # r15 = F
    movq    24(%rsp), %rax      # rax = C
    movq    32(%rsp), %rcx      # rcx = D

    xorq    %rbx, %rbx          # i = 0
.L2_i:
    cmpq    %rbx, %r12
    jae     .L2_done
    # C_row = C + i*nm = rax + rbx*r14
    movq    %r14, %rdx
    imulq   %rbx, %rdx
    addq    %rax, %rdx          # rdx = &C[i][0]

    xorq    %r8, %r8            # j = 0
.L2_j:
    cmpq    %r8, %r13
    jae     .L2_j_done
    # D_col_base = D + j = rcx + r8
    movq    %rcx, %r9
    addq    %r8, %r9            # r9 = &D[0][j]

    xorps   %xmm0, %xmm0
    xorq    %r11, %r11          # k = 0
.L2_k:
    cmpq    %r11, %r14
    jae     .L2_k_done
    movsd   0(%rdx, %r11, 8), %xmm1
    # D[k][j] = r9 + k*nl*8
    movq    %r13, %rax
    imulq   %r11, %rax
    leaq    0(,%rax,8), %rax   # k*nl*8
    addq    %r9, %rax
    movsd   (%rax), %xmm2
    mulsd   %xmm2, %xmm0
    incq    %r11
    jmp     .L2_k
.L2_k_done:
    # Store F[i*nl+j]
    movq    %r13, %rax
    imulq   %rbx, %rax
    addq    %r8, %rax
    leaq    0(,%rax,8), %rax   # 8*(i*nl+j)
    addq    %r15, %rax
    movsd   %xmm0, (%rax)

    incq    %r8
    jmp     .L2_j
.L2_j_done:
    incq    %rbx
    jmp     .L2_i
.L2_done:

    # ============ Phase 3: G = E * F ============
    # G[i*nl+j] = sum_{k=0}^{nj-1} E[i*nj+k] * F[k*nl+j]
    # i: 0..ni-1, j: 0..nl-1, k: 0..nj-1

    movq    48(%rsp), %r12      # r12 = ni
    movq    72(%rsp), %r13      # r13 = nl
    movq    56(%rsp), %r14      # r14 = nj (inner dim)
    movq    40(%rsp), %r15      # r15 = G
    movq    88(%rsp), %rax      # rax = E
    movq    16(%rsp), %rcx      # rcx = F

    xorq    %rbx, %rbx          # i = 0
.L3_i:
    cmpq    %rbx, %r12
    jae     .L3_done
    # E_row = E + i*nj = rax + rbx*r14
    movq    %r14, %rdx
    imulq   %rbx, %rdx
    addq    %rax, %rdx          # rdx = &E[i][0]

    xorq    %r8, %r8            # j = 0
.L3_j:
    cmpq    %r8, %r13
    jae     .L3_j_done
    # F_col_base = F + j = rcx + r8
    movq    %rcx, %r9
    addq    %r8, %r9            # r9 = &F[0][j]

    xorps   %xmm0, %xmm0
    xorq    %r11, %r11          # k = 0
.L3_k:
    cmpq    %r11, %r14
    jae     .L3_k_done
    movsd   0(%rdx, %r11, 8), %xmm1
    # F[k][j] = r9 + k*nl*8
    movq    %r13, %rax
    imulq   %r11, %rax
    leaq    0(,%rax,8), %rax   # k*nl*8
    addq    %r9, %rax
    movsd   (%rax), %xmm2
    mulsd   %xmm2, %xmm0
    incq    %r11
    jmp     .L3_k
.L3_k_done:
    # Store G[i*nl+j]
    movq    %r13, %rax
    imulq   %rbx, %rax
    addq    %r8, %rax
    leaq    0(,%rax,8), %rax   # 8*(i*nl+j)
    addq    %r15, %rax
    movsd   %xmm0, (%rax)

    incq    %r8
    jmp     .L3_j
.L3_j_done:
    incq    %rbx
    jmp     .L3_i
.L3_done:

    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
