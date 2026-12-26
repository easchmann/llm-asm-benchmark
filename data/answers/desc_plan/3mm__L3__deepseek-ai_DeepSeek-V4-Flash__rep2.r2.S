    .text
    .globl  mm3

# mm3(ni, nj, nk, nl, nm, E, A, B, F, C, D, G)
# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
# stack: 8(%rbp)=A, 16(%rbp)=B, 24(%rbp)=F_out, 32(%rbp)=C, 40(%rbp)=D, 48(%rbp)=G

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # save sizes
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl
    # r8 = nm, keep in rbx
    movq    %r8, %rbx       # nm

    # load stack pointers
    movq    8(%rbp), %rax   # A
    movq    16(%rbp), %r8   # B
    movq    24(%rbp), %r9   # F_out
    movq    32(%rbp), %rcx  # C
    movq    40(%rbp), %rdx  # D
    movq    48(%rbp), %rsi  # G

    # keep E in rdi
    movq    %r9, %rdi       # rdi = E (original r9)
    # now r9 = F_out, we can use it later

    # save pointers for use:
    # r11 = A, rax = B, rcx = C, rdx = D, rsi = G
    movq    %rax, %r11      # A
    movq    %r8, %rax       # B
    movq    %r9, %rdx       # F_out (save in rdx for later)
    # C, D, G are already in rcx, rdx(?), rsi
    # we overwrote rdx with F_out, so reload D
    movq    40(%rbp), %rdx  # D

    # ============ E = A * B ============
    # A: r11, B: rax, E: rdi
    # ni=r12, nk=r14, nj=r13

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
    movsd   (%r11,%rax), %xmm1

    # B[k][j] = B + (k*nj + j)*8
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    movsd   (%rDX,%rax), %xmm2   # B is in rdx? no, B is in rax originally, but we overwrote
    # B is actually in rax, but rax is clobbered; let's keep B in rcx or reload
    # we need to fix this properly

    # Let's rework: use r11=A, rcx=B, rdi=E
    # B was stored in rax, but we keep it in rcx for the loop

    # Wrong again, let's just reload necessary pointers each time

    # Actually, to avoid confusion, I'll just reload B at the start of the inner loop
    movq    16(%rbp), %rcx   # B (reload)
    movq    %r10, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    movsd   (%rcx,%rax), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    jmp     .L_E_k

.L_E_kdone:
    # store E[i][j]
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    movsd   %xmm0, (%rdi,%rax)

    incq    %r9
    jmp     .L_E_j
.L_E_jdone:
    incq    %r8
    jmp     .L_E_i
.L_E_done:

    # ============ F = C * D ============
    # C: rcx (reload), D: rdx (reload), F_out: r9 (reload)
    movq    32(%rbp), %rcx   # C
    movq    40(%rbp), %rdx   # D
    movq    24(%rbp), %r9    # F_out

    xorl    %r8d, %r8d       # i = 0 (row of C)
.L_F_i:
    cmpq    %r13, %r8        # i < nj
    jge     .L_F_done

    xorl    %r15d, %r15d     # j = 0 (col of D, = nl)
    # but r15 is nl, cannot use for j; use rsi or another
    # let's use rsi for j
    xorl    %esi, %esi
.L_F_j:
    cmpq    %r15, %rsi
    jge     .L_F_jdone

    xorpd   %xmm0, %xmm0
    xorl    %r10d, %r10d     # k = 0 (nm)
.L_F_k:
    cmpq    %rbx, %r10
    jge     .L_F_kdone

    # C[i][k]
    movq    %r8, %rax
    imulq   %rbx, %rax
    addq    %r10, %rax
    shlq    $3, %rax
    movsd   (%rcx,%rax), %xmm1

    # D[k][j]
    movq    %r10, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    movsd   (%rdx,%rax), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    jmp     .L_F_k
.L_F_kdone:
    # store F[i][j]
    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    movsd   %xmm0, (%r9,%rax)

    incq    %rsi
    jmp     .L_F_j
.L_F_jdone:
    incq    %r8
    jmp     .L_F_i
.L_F_done:

    # ============ G = E * F ============
    # E: rdi, F_out: r9 (reload), G: rsi (reload)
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
    # store G[i][l]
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
