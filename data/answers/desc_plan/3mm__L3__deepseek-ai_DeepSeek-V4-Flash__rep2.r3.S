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

    # Save sizes in callee-saved registers
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl
    movq    %r8, %rbx       # nm

    # Save E in a callee-saved register too
    # We'll use rbp-8 as a temp slot for E
    movq    %r9, -8(%rbp)

    # Load all matrix pointers from stack into callee-saved regs where possible
    # r11 = A, r10 = B, but these are caller-saved, so reload as needed
    # For safety, we'll load pointers right before each multiplication

    # ============ E = A * B ============
    # Load pointers
    movq    8(%rbp), %r11    # A
    movq    16(%rbp), %r10   # B
    movq    -8(%rbp), %r9    # E

    xorl    %r8d, %r8d       # i = 0
.L_E_i:
    cmpq    %r12, %r8
    jge     .L_E_done

    xorl    %rsi, %rsi       # j = 0
.L_E_j:
    cmpq    %r13, %rsi
    jge     .L_E_jdone

    xorpd   %xmm0, %xmm0     # sum = 0.0
    xorl    %rdi, %rdi       # k = 0
.L_E_k:
    cmpq    %r14, %rdi
    jge     .L_E_kdone

    # A[i][k] = A + (i*nk + k)*8
    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %rdi, %rax
    shlq    $3, %rax
    movsd   (%r11,%rax), %xmm1

    # B[k][j] = B + (k*nj + j)*8
    movq    %rdi, %rax
    imulq   %r13, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    movsd   (%r10,%rax), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdi
    jmp     .L_E_k

.L_E_kdone:
    # store E[i][j]
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    movsd   %xmm0, (%r9,%rax)

    incq    %rsi
    jmp     .L_E_j
.L_E_jdone:
    incq    %r8
    jmp     .L_E_i
.L_E_done:

    # ============ F = C * D ============
    # Load pointers
    movq    32(%rbp), %r11   # C
    movq    40(%rbp), %r10   # D
    movq    24(%rbp), %r9    # F_out

    xorl    %r8d, %r8d       # i = 0 (row of C, up to nj)
.L_F_i:
    cmpq    %r13, %r8        # i < nj
    jge     .L_F_done

    xorl    %rsi, %rsi       # j = 0 (col of D, up to nl)
.L_F_j:
    cmpq    %r15, %rsi
    jge     .L_F_jdone

    xorpd   %xmm0, %xmm0
    xorl    %rdi, %rdi       # k = 0 (nm)
.L_F_k:
    cmpq    %rbx, %rdi
    jge     .L_F_kdone

    # C[i][k]
    movq    %r8, %rax
    imulq   %rbx, %rax
    addq    %rdi, %rax
    shlq    $3, %rax
    movsd   (%r11,%rax), %xmm1

    # D[k][j]
    movq    %rdi, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    movsd   (%r10,%rax), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdi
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
    # Load pointers
    movq    -8(%rbp), %r11   # E
    movq    24(%rbp), %r10   # F_out
    movq    48(%rbp), %r9    # G

    xorl    %r8d, %r8d       # i = 0
.L_G_i:
    cmpq    %r12, %r8
    jge     .L_G_done

    xorl    %rsi, %rsi       # l = 0
.L_G_l:
    cmpq    %r15, %rsi
    jge     .L_G_ldone

    xorpd   %xmm0, %xmm0
    xorl    %rdi, %rdi       # j = 0
.L_G_j:
    cmpq    %r13, %rdi
    jge     .L_G_jdone

    # E[i][j]
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %rdi, %rax
    shlq    $3, %rax
    movsd   (%r11,%rax), %xmm1

    # F[j][l]
    movq    %rdi, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    movsd   (%r10,%rax), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdi
    jmp     .L_G_j
.L_G_jdone:
    # store G[i][l]
    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    movsd   %xmm0, (%r9,%rax)

    incq    %rsi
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
