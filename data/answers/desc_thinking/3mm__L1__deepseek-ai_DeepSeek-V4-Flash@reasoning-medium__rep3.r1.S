.text
.globl mm3
mm3:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp              # local space to store E pointer

    # Save E pointer (9th arg) to local slot at -48(%rbp)
    movq  %r9, -48(%rbp)

    # Save sizes in callee-saved registers
    movq  %rdi, %rbx            # ni
    movq  %rsi, %r12            # nj
    movq  %rdx, %r13            # nk
    movq  %rcx, %r14            # nl
    movq  %r8,  %r15            # nm

    # ------------------------------------------------------------------
    # Phase 1: E = A * B   (A: ni x nk, B: nk x nj, E: ni x nj)
    # ------------------------------------------------------------------
    movq  16(%rbp), %rax        # A
    movq  24(%rbp), %rcx        # B
    movq  -48(%rbp), %rdx       # E

    xorq  %r8, %r8              # i = 0
L1_iloop:
    cmpq  %rbx, %r8
    jge   L1_iend
    xorq  %r9, %r9              # j = 0
L1_jloop:
    cmpq  %r12, %r9
    jge   L1_jend
    xorpd %xmm0, %xmm0          # sum = 0.0
    xorq  %r10, %r10            # k = 0
L1_kloop:
    cmpq  %r13, %r10
    jge   L1_kend
    # load A[i][k]
    movq  %r8, %r11
    imulq %r13, %r11
    addq  %r10, %r11
    movsd (%rax,%r11,8), %xmm1
    # multiply by B[k][j]
    movq  %r10, %r11
    imulq %r12, %r11
    addq  %r9, %r11
    mulsd (%rcx,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    incq  %r10
    jmp   L1_kloop
L1_kend:
    # store E[i][j]
    movq  %r8, %r11
    imulq %r12, %r11
    addq  %r9, %r11
    movsd %xmm0, (%rdx,%r11,8)
    incq  %r9
    jmp   L1_jloop
L1_jend:
    incq  %r8
    jmp   L1_iloop
L1_iend:

    # ------------------------------------------------------------------
    # Phase 2: F = C * D   (C: nj x nm, D: nm x nl, F: nj x nl)
    # ------------------------------------------------------------------
    movq  40(%rbp), %rax        # C
    movq  48(%rbp), %rcx        # D
    movq  32(%rbp), %rdx        # F

    xorq  %r8, %r8              # i = 0 (row of C, also row of F)
L2_iloop:
    cmpq  %r12, %r8             # i < nj
    jge   L2_iend
    xorq  %r9, %r9              # j = 0 (col of F)
L2_jloop:
    cmpq  %r14, %r9             # j < nl
    jge   L2_jend
    xorpd %xmm0, %xmm0          # sum = 0.0
    xorq  %r10, %r10            # k = 0
L2_kloop:
    cmpq  %r15, %r10            # k < nm
    jge   L2_kend
    # load C[i][k]
    movq  %r8, %r11
    imulq %r15, %r11
    addq  %r10, %r11
    movsd (%rax,%r11,8), %xmm1
    # multiply by D[k][j]
    movq  %r10, %r11
    imulq %r14, %r11
    addq  %r9, %r11
    mulsd (%rcx,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    incq  %r10
    jmp   L2_kloop
L2_kend:
    # store F[i][j]
    movq  %r8, %r11
    imulq %r14, %r11
    addq  %r9, %r11
    movsd %xmm0, (%rdx,%r11,8)
    incq  %r9
    jmp   L2_jloop
L2_jend:
    incq  %r8
    jmp   L2_iloop
L2_iend:

    # ------------------------------------------------------------------
    # Phase 3: G = E * F   (E: ni x nj, F: nj x nl, G: ni x nl)
    # ------------------------------------------------------------------
    movq  -48(%rbp), %rax       # E
    movq  32(%rbp), %rcx        # F
    movq  56(%rbp), %rdx        # G

    xorq  %r8, %r8              # i = 0 (row of E/G)
L3_iloop:
    cmpq  %rbx, %r8             # i < ni
    jge   L3_iend
    xorq  %r9, %r9              # j = 0 (col of F/G)
L3_jloop:
    cmpq  %r14, %r9             # j < nl
    jge   L3_jend
    xorpd %xmm0, %xmm0          # sum = 0.0
    xorq  %r10, %r10            # k = 0
L3_kloop:
    cmpq  %r12, %r10            # k < nj
    jge   L3_kend
    # load E[i][k]
    movq  %r8, %r11
    imulq %r12, %r11
    addq  %r10, %r11
    movsd (%rax,%r11,8), %xmm1
    # multiply by F[k][j]
    movq  %r10, %r11
    imulq %r14, %r11
    addq  %r9, %r11
    mulsd (%rcx,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    incq  %r10
    jmp   L3_kloop
L3_kend:
    # store G[i][j]
    movq  %r8, %r11
    imulq %r14, %r11
    addq  %r9, %r11
    movsd %xmm0, (%rdx,%r11,8)
    incq  %r9
    jmp   L3_jloop
L3_jend:
    incq  %r8
    jmp   L3_iloop
L3_iend:

    # ------------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------------
    addq  $8, %rsp              # remove local space
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
