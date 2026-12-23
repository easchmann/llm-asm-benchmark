# mm3.S
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G);
#
# Computes G = (A*B)(C*D)
# Stack layout after pushes (rsp-aligned):
#   0(%rsp)  = saved rbp
#   8(%rsp)  = saved rbx
#   16(%rsp) = saved r12
#   24(%rsp) = saved r13
#   32(%rsp) = saved r14
#   40(%rsp) = saved r15
#   48(%rsp) = saved r10 (temp row stride)
#   56(%rsp) = saved E
#   64(%rsp) = saved F
#   72(%rsp) = saved G
#   80(%rsp) = A   (original 8(%rsp) after retaddr = 7*8+8=64? Let's compute)
# After retaddr(8) + 6 pushes(48) = 56 bytes used, rsp changed by 56.
# So original stack args at +8(%rsp_orig) now at 64(%rsp).
# Let me be very precise.

# On entry:
#   0(%rsp): return address
#   8(%rsp): A
#   16(%rsp): B
#   24(%rsp): F
#   32(%rsp): C
#   40(%rsp): D
#   48(%rsp): G

# After 6 pushes: rsp decreased by 48
#   A at 56(%rsp)
#   B at 64(%rsp)
#   F at 72(%rsp)
#   C at 80(%rsp)
#   D at 88(%rsp)
#   G at 96(%rsp)

# We'll use callee-saved registers:
#   r12 = ni
#   r13 = nj
#   r14 = nk
#   r15 = nl
#   rbx = nm
#   rbp = E (saved)
# We clobber rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11 freely in loops.

    .section .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12        # r12 = ni
    movq    %rsi, %r13        # r13 = nj
    movq    %rdx, %r14        # r14 = nk
    movq    %rcx, %r15        # r15 = nl
    movq    %r8,  %rbx        # rbx = nm
    movq    %r9,  %rbp        # rbp = E

    # ---- Zero E (ni*nj doubles) ----
    movq    %r12, %rax
    imulq   %r13, %rax
    leaq    (%rbp), %rdi
    pxor    %xmm0, %xmm0
    movq    %rax, %rcx
ze_L:
    testq   %rcx, %rcx
    jz      ze_D
    decq    %rcx
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    jmp     ze_L
ze_D:

    # ---- Zero F (nj*nl doubles) ----
    movq    72(%rsp), %rdi     # F
    movq    %r13, %rax
    imulq   %r15, %rax
    movq    %rax, %rcx
zf_L:
    testq   %rcx, %rcx
    jz      zf_D
    decq    %rcx
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    jmp     zf_L
zf_D:

    # ---- Compute E = A * B ----
    # For each (i, k), broadcast A[i][k] and scale-add row B[k] into row E[i]
    xorq    %r8, %r8           # i = 0
ea_i:
    cmpq    %r8, %r12
    jle     ea_idone

    xorq    %r9, %r9           # k = 0
ea_k:
    cmpq    %r9, %r14
    jle     ea_kdone

    # Load scalar A[i][k]
    movq    %r8, %rax
    imulq   %r14, %rax         # i*nk
    addq    %r9, %rax
    movq    56(%rsp), %rsi     # A
    movsd   (%rsi, %rax, 8), %xmm0
    movddup %xmm0, %xmm0       # broadcast to both lanes

    # Base ptr for B[k]  (B + k*nj)
    movq    %r9, %rax
    imulq   %r13, %rax
    movq    64(%rsp), %rsi     # B
    leaq    (%rsi, %rax, 8), %rsi

    # Base ptr for E[i]  (E + i*nj)
    movq    %r8, %rax
    imulq    %r13, %rax
    leaq    (%rbp, %rax, 8), %rdi

    # Inner loop over j (process 2 at a time)
    xorq    %rdx, %rdx
ea_j:
    movq    %r13, %rcx
    subq    %rdx, %rcx
    cmpq    $2, %rcx
    jl      ea_jtail

    movupd  (%rsi, %rdx, 8), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  (%rdi, %rdx, 8), %xmm2
    addpd   %xmm1, %xmm2
    movupd  %xmm2, (%rdi, %rdx, 8)
    addq    $2, %rdx
    jmp     ea_j

ea_jtail:
    testq   %rcx, %rcx
    jz      ea_jdone
    movsd   (%rsi, %rdx, 8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rdi, %rdx, 8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi, %rdx, 8)
ea_jdone:
    incq    %r9
    jmp     ea_k
ea_kdone:
    incq    %r8
    jmp     ea_i
ea_idone:

    # ---- Compute F = C * D ----
    xorq    %r8, %r8           # j = 0
fc_j:
    cmpq    %r8, %r13
    jle     fc_jdone

    xorq    %r9, %r9           # m = 0
fc_m:
    cmpq    %r9, %rbx
    jle     fc_mdone

    # Load scalar C[j][m]
    movq    %r8, %rax
    imulq   %rbx, %rax
    addq    %r9, %rax
    movq    80(%rsp), %rsi     # C
    movsd   (%rsi, %rax, 8), %xmm0
    movddup %xmm0, %xmm0

    # Base ptr for D[m]  (D + m*nl)
    movq    %r9, %rax
    imulq   %r15, %rax
    movq    88(%rsp), %rsi     # D
    leaq    (%rsi, %rax, 8), %rsi

    # Base ptr for F[j]  (F + j*nl)
    movq    %r8, %rax
    imulq   %r15, %rax
    movq    72(%rsp), %rdi     # F
    leaq    (%rdi, %rax, 8), %rdi

    xorq    %rdx, %rdx
fc_l:
    movq    %r15, %rcx
    subq    %rdx, %rcx
    cmpq    $2, %rcx
    jl      fc_ltail

    movupd  (%rsi, %rdx, 8), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  (%rdi, %rdx, 8), %xmm2
    addpd   %xmm1, %xmm2
    movupd  %xmm2, (%rdi, %rdx, 8)
    addq    $2, %rdx
    jmp     fc_l

fc_ltail:
    testq   %rcx, %rcx
    jz      fc_ldone
    movsd   (%rsi, %rdx, 8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rdi, %rdx, 8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi, %rdx, 8)
fc_ldone:
    incq    %r9
    jmp     fc_m
fc_mdone:
    incq    %r8
    jmp     fc_j
fc_jdone:

    # ---- Zero G (ni*nl doubles) ----
    movq    96(%rsp), %rdi     # G
    movq    %r12, %rax
    imulq   %r15, %rax
    pxor    %xmm0, %xmm0
    movq    %rax, %rcx
zg_L:
    testq   %rcx, %rcx
    jz      zg_D
    decq    %rcx
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    jmp     zg_L
zg_D:

    # ---- Compute G = E * F ----
    xorq    %r8, %r8           # i = 0
fg_i:
    cmpq    %r8, %r12
    jle     fg_idone

    xorq    %r9, %r9           # j = 0
fg_j:
    cmpq    %r9, %r13
    jle     fg_jdone

    # Load scalar E[i][j]
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    movsd   (%rbp, %rax, 8), %xmm0
    movddup %xmm0, %xmm0

    # Base ptr for F[j]  (F + j*nl)
    movq    %r9, %rax
    imulq   %r15, %rax
    movq    72(%rsp), %rsi     # F
    leaq    (%rsi, %rax, 8), %rsi

    # Base ptr for G[i]  (G + i*nl)
    movq    %r8, %rax
    imulq   %r15, %rax
    movq    96(%rsp), %rdi     # G
    leaq    (%rdi, %rax, 8), %rdi

    xorq    %rdx, %rdx
fg_l:
    movq    %r15, %rcx
    subq    %rdx, %rcx
    cmpq    $2, %rcx
    jl      fg_ltail

    movupd  (%rsi, %rdx, 8), %xmm1
    mulpd   %xmm0, %xmm1
    movupd  (%rdi, %rdx, 8), %xmm2
    addpd   %xmm1, %xmm2
    movupd  %xmm2, (%rdi, %rdx, 8)
    addq    $2, %rdx
    jmp     fg_l

fg_ltail:
    testq    %rcx, %rcx
    jz      fg_ldone
    movsd   (%rsi, %rdx, 8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rdi, %rdx, 8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi, %rdx, 8)
fg_ldone:
    incq    %r9
    jmp     fg_j
fg_jdone:
    incq    %r8
    jmp     fg_i
fg_idone:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
