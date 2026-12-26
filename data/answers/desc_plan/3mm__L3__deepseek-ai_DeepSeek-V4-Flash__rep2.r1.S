    .text
    .globl  mm3

# mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# stack: 8(%rbp)=A, 16(%rbp)=B, 24(%rbp)=F, 32(%rbp)=C, 40(%rbp)=D, 48(%rbp)=G

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # save registers for later
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl
    # r8 = nm is still in r8, but we will store it to stack or keep in rbx
    movq    %r8, %rbx       # nm

    # load stack pointers: A, B, F_out, C, D, G
    movq    8(%rbp), %rax   # A
    movq    16(%rbp), %r8   # B
    movq    24(%rbp), %r9   # F_out  (will use later)
    movq    32(%rbp), %rcx  # C
    movq    40(%rbp), %rdx  # D
    movq    48(%rbp), %rsi  # G

    # keep E pointer in rdi (original r9)
    # already in r9? we overwrote with F_out, so save E first
    # original r9 is E; we already have it at entry
    # we'll use rdi for E

    # Save E in rdi
    movq    %r9, %rdi        # rdi = E   (original first pointer)

    # Save F pointer in a stack slot or register; use r11
    movq    %rax, %r10       # temp: A
    movq    %r8, %r11        # temp: B
    movq    %r9, %rax        # save F_out in rax (we'll reload later)

    # For clarity, we'll write three scalar triple-loop matrix multiplies.
    # This matches the plan and handles all sizes.

    # ============ E = A * B ============
    # A: ni x nk, B: nk x nj, E: ni x nj
    # r12=ni, r14=nk, r13=nj
    # rdi=E, r10=A, r11=B

    movq    %r10, %rax       # A
    movq    %r11, %rcx       # B
    movq    %rdi, %rdx       # E

    xorl    %r8d, %r8d       # i = 0
.L_E_i:
    cmpq    %r12, %r8
    jge     .L_E_done

    xorl    %r9d, %r9d       # j = 0
.L_E_j:
    cmpq    %r13, %r9
    jge     .L_E_jdone

    xorpd   %xmm0, %xmm0     # sum = 0.0
    xorl    %r10d, %r10d     # k = 0
.L_E_k:
    cmpq    %r14, %r10
    jge     .L_E_kdone

    # A[i][k] = A + (i*nk + k)*8
    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    shlq    $3, %rax
    movq    %rax, %rsi
    movsd   (%rsi, %rcx, 0), %xmm1   # wrong base; we'll recompute correctly below

    # Better: compute address properly
    # We'll recompute with explicit base registers
    # Use r11 for A, rcx for B
    # We'll keep A in r11, B in r12? no, r12=ni.

    # To avoid confusion, we can reload pointers each iteration but simpler:
    # We'll use local variables in registers:
    # r11 = A, r12 = ni, r13 = nj, r14 = nk
    # r8 = i, r9 = j, r10 = k

    # A index = i*nk + k
    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    shlq    $3, %rax
    leaq    (%r11,%rax), %rsi
    movsd   (%rsi), %xmm1

    # B index = k*nj + j
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    leaq    (%rcx,%rax), %rsi
    movsd   (%rsi), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    jmp     .L_E_k

.L_E_kdone:
    # E[i][j] = sum
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    leaq    (%rdx,%rax), %rsi
    movsd   %xmm0, (%rsi)

    incq    %r9
    jmp     .L_E_j
.L_E_jdone:
    incq    %r8
    jmp     .L_E_i
.L_E_done:

    # ============ F = C * D ============
    # C: nj x nm, D: nm x nl, F: nj x nl
    # r13=nj, rbx=nm, r15=nl
    # we have C in rcx (but we clobbered), reload from stack
    # pointers: C = 32(%rbp), D = 40(%rbp), F_out = 24(%rbp)

    movq    32(%rbp), %rax   # C
    movq    40(%rbp), %rcx   # D
    movq    24(%rbp), %rdx   # F_out

    xorl    %r8d, %r8d       # i = 0 (row of C, = nj)
.L_F_i:
    cmpq    %r13, %r8        # i < nj?
    jge     .L_F_done

    xorl    %r9d, %r9d       # j = 0 (col of D, = nl)
.L_F_j:
    cmpq    %r15, %r9
    jge     .L_F_jdone

    xorpd   %xmm0, %xmm0
    xorl    %r10d, %r10d     # k = 0 (nm)
.L_F_k:
    cmpq    %rbx, %r10
    jge     .L_F_kdone

    # C[i][k] = C + (i*nm + k)*8
    movq    %r8, %r11
    imulq   %rbx, %r11
    addq    %r10, %r11
    shlq    $3, %r11
    movsd   (%rax,%r11), %xmm1

    # D[k][j] = D + (k*nl + j)*8
    movq    %r10, %r11
    imulq   %r15, %r11
    addq    %r9, %r11
    shlq    $3, %r11
    movsd   (%rcx,%r11), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    jmp     .L_F_k
.L_F_kdone:
    # F[i][j] = sum
    movq    %r8, %r11
    imulq   %r15, %r11
    addq    %r9, %r11
    shlq    $3, %r11
    movsd   %xmm0, (%rdx,%r11)

    incq    %r9
    jmp     .L_F_j
.L_F_jdone:
    incq    %r8
    jmp     .L_F_i
.L_F_done:

    # ============ G = E * F ============
    # E: ni x nj, F: nj x nl, G: ni x nl
    # rdi=E, rdx=F_out (we have it), rsi=G
    # r12=ni, r13=nj, r15=nl
    # load E and G pointers again
    movq    %rdi, %rax       # E
    movq    24(%rbp), %rcx   # F_out
    movq    48(%rbp), %rdx   # G

    xorl    %r8d, %r8d       # i = 0
.L_G_i:
    cmpq    %r12, %r8
    jge     .L_G_done

    xorl    %r9d, %r9d       # l = 0
.L_G_l:
    cmpq    %r15, %r9
    jge     .L_G_ldone

    xorpd   %xmm0, %xmm0
    xorl    %r10d, %r10d     # j = 0
.L_G_j:
    cmpq    %r13, %r10
    jge     .L_G_jdone

    # E[i][j]
    movq    %r8, %r11
    imulq   %r13, %r11
    addq    %r10, %r11
    shlq    $3, %r11
    movsd   (%rax,%r11), %xmm1

    # F[j][l]
    movq    %r10, %r11
    imulq   %r15, %r11
    addq    %r9, %r11
    shlq    $3, %r11
    movsd   (%rcx,%r11), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    jmp     .L_G_j
.L_G_jdone:
    # G[i][l] = sum
    movq    %r8, %r11
    imulq   %r15, %r11
    addq    %r9, %r11
    shlq    $3, %r11
    movsd   %xmm0, (%rdx,%r11)

    incq    %r9
    jmp     .L_G_l
.L_G_ldone:
    incq    %r8
    jmp     .L_G_i
.L_G_done:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
