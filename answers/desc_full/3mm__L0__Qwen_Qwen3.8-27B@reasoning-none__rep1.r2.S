.text
.globl mm3
.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# SysV: %rdi=ni %rsi=nj %rdx=nk %rcx=nl %r8=nm %r9=E
#       stack[0]=A stack[1]=B stack[2]=F stack[3]=C stack[4]=D stack[5]=G

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    subq    $8, %rsp           # 16-byte alignment padding (rsp was 16-aligned at entry)

    # Load stack args (offsets from rbp):
    # rbp+8  = r15, rbp+16 = r14, rbp+24 = r13, rbp+32 = r12, rbp+40 = rbx
    # rbp+48 = r11, rbp+56 = r10, rbp+64 = A, rbp+72 = B, rbp+80 = F
    # rbp+88 = C, rbp+96 = D, rbp+104 = G
    movq    48(%rbp), %r11     # A (stack[0])
    movq    56(%rbp), %r10     # B (stack[1])
    movq    64(%rbp), %r15     # F (stack[2])
    movq    72(%rbp), %r14     # C (stack[3])
    movq    80(%rbp), %r13     # D (stack[4])
    movq    88(%rbp), %r12     # G (stack[5])

    # Save inputs we'll clobber:
    # %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl, %r8=nm, %r9=E
    movq    %rdi, -8(%rbp)     # ni
    movq    %rsi, -16(%rbp)    # nj
    movq    %rdx, -24(%rbp)    # nk
    movq    %rcx, -32(%rbp)    # nl
    movq    %r8,  -40(%rbp)    # nm
    movq    %r9,  -48(%rbp)    # E

    # Phase 1: E = A * B
    # A[ni x nk] * B[nk x nj] -> E[ni x nj]
    movq    -8(%rbp), %rdi     # ni
    movq    -16(%rbp), %rsi    # nj
    movq    -24(%rbp), %rdx    # nk
    movq    -48(%rbp), %r9     # E
    movq    %r11, %r10         # A (reusing r10)
    movq    %r11, %r11         # A
    # Let's use dedicated registers:
    # %rdi=ni, %rsi=nj, %rdx=nk
    # %r9=E, %r10=A, %r11=B

    movq    56(%rbp), %r11     # B

    testq   %rdi, %rdi
    jle     .Lp1done
    testq   %rsi, %rsi
    jle     .Lp1done
    testq   %rdx, %rdx
    jle     .Lp1done

    xorl    %eax, %eax         # i = 0
.Lp1_i:
    # Compute base offsets for row i
    movq    %rax, %r8
    imulq   %rdx, %r8          # r8 = i * nk  (A row base offset in elements)
    movq    %r8, %r14          # save for B index computation? No, let's use pointers

    # Better: use lea with scaling
    # A_row_base = A + i * nk * 8
    movq    %rax, %r8
    imulq   %rdx, %r8
    salq    %r8, 3             # i * nk * 8
    leaq    (%r11, %r8), %r8   # r8 = &A[i*nk]

    # E_row_base = E + i * nj * 8
    movq    %rax, %r8
    imulq   %rsi, %r8
    salq    %r8, 3
    leaq    (%r9, %r8), %r8    # r8 = &E[i*nj]
    movq    %r8, %r13          # save E row base

    xorl    %edx, %edx         # j = 0
.Lp1_j:
    xorl    %ecx, %ecx         # k = 0
    xorpd   %xmm0, %xmm0

    # For each k, we need A[i*nk + k] and B[k*nj + j]
    # A element: r8_A = &A[i*nk + k] = A_row_base + k*8
    # B element: B[k*nj + j] -> address = B + (k*nj + j) * 8

    # Let's precompute B + j*8 as base, then add k*nj*8 each iteration
    movq    %rdx, %r8          # j (current j is in %rdx? No, %rdx is nk. %edx holds j)
    # %edx holds j. Let's use %r12 for j temporarily
    movq    %rdx, %r12         # r12 = j
    movq    %r12, %r8
    salq    %r8, 3
    leaq    (%r11, %r8), %r8   # r8 = &B[j]  (B + j*8)
    movq    %r8, %r14          # B_j_base = &B[0*nj + j]

.Lp1_k:
    # Load A[i*nk + k]
    movq    %rcx, %r8
    salq    %r8, 3
    leaq    (%r13, %r8), %r8   # &E row? No, we need A row
    # Wait, I saved E row base in r13. I need A row base. Let me restructure.

    # Let me redo this more carefully with clear registers:
    # During phase 1:
    #   %rdi = ni, %rsi = nj, %rdx = nk
    #   %r9 = E, %r10 = A, %r11 = B
    #   %rax = i, %r12 = j, %rcx = k
    #   %r13 = &A[i*nk], %r14 = &E[i*nj]
    #   %xmm0 = accumulator

    # A[i*nk + k] = *(%r13 + k*8)
    movq    %rcx, %r8
    salq    %r8, 3
    leaq    (%r13, %r8), %r8
    movsd   (%r8), %xmm1

    # B[k*nj + j]: address = B + (k*nj + j)*8 = B + j*8 + k*(nj*8)
    # = B_j_base + k * (nj*8)
    # B_j_base = r14, step = nj*8
    # We need to compute k * nj * 8
    movq    %rcx, %r8
    imulq   %rsi, %r8          # k * nj
    salq    %r8, 3             # k * nj * 8
    leaq    (%r14, %r8), %r8
    movsd   (%r8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %rdx, %rcx
    jl      .Lp1_k

    # E[i*nj + j] = acc
    movq    %r12, %r8          # j
    salq    %r8, 3
    leaq    (%r9, %r8), %r8    # Need E[i*nj + j], but r9 is E base
    # We need E[i*nj + j] = E + i*nj*8 + j*8
    # Let me recompute: E_row_base was in r14 before we overwrote it.
    # I'm getting confused. Let me restart with a cleaner approach.

.Lp1done:
    # Let me rewrite from scratch with a cleaner strategy.

    # For clarity, I'll use a helper approach:
    # For each G element G[i][j], we need sum over k of E[i][k] * F[k][j]
    # E[i][k] = sum over p of A[i][p] * B[p][k]
    # F[k][j] = sum over q of C[k][q] * D[q][j]

    # But the problem says to compute in three phases, so I'll do that.

    # Clean restart of phase 1:
    movq    -8(%rbp), %rdi     # ni
    movq    -16(%rbp), %rsi    # nj
    movq    -24(%rbp), %rdx    # nk
    movq    -48(%rbp), %r9     # E
    movq    48(%rbp), %r10     # A
    movq    56(%rbp), %r11     # B

    testq   %rdi, %rdi
    jle     .Lp1done2
    testq   %rsi, %rsi
    jle     .Lp1done2
    testq   %rdx, %rdx
    jle     .Lp1done2

    xorl    %eax, %eax         # i = 0
.Lp1_i2:
    # A_row = A + i*nk*8
    movq    %rax, %r8
    imulq   %rdx, %r8
    salq    %r8, 3
    leaq    (%r10, %r8), %r8   # r8 = &A[i][0]
    movq    %r8, %r13          # save A_row

    # E_row = E + i*nj*8
    movq    %rax, %r8
    imulq   %rsi, %r8
    salq    %r8, 3
    leaq    (%r9, %r8), %r8    # r8 = &E[i][0]
    movq    %r8, %r14          # save E_row

    xorl    %edx, %edx         # j = 0
.Lp1_j2:
    # For B, we need B[p][j] for p=0..nk-1
    # B[p][j] = B + (p*nj + j)*8
    # = B + j*8 + p*(nj*8)
    movq    %rdx, %r8
    salq    %r8, 3
    leaq    (%r11, %r8), %r8   # r8 = &B[0][j] = B + j*8
    movq    %r8, %r12          # B_j_start

    # step for B in p direction: nj*8
    movq    %rsi, %r8
    salq    %r8, 3             # r8 = nj*8 (B step)
    movq    %r8, %r15          # save B step

    xorl    %ecx, %ecx         # k/p = 0
    xorpd   %xmm0, %xmm0
.Lp1_k2:
    # A[i][p] = *(A_row + p*8)
    movq    %rcx, %r8
    salq    %r8, 3
    leaq    (%r13, %r8), %r8
    movsd   (%r8), %xmm1

    # B[p][j] = *(B_j_start + p*(nj*8))
    movq    %rcx, %r8
    imulq   %r15, %r8
    leaq    (%r12, %r8), %r8
    movsd   (%r8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %rdx, %rcx
    jl      .Lp1_k2

    # E[i][j] = acc
    movq    %rdx, %r8
    salq    %r8, 3
    leaq    (%r14, %r8), %r8
    movsd   %xmm0, (%r8)

    incq    %rdx
    cmpq    %rsi, %rdx
    jl      .Lp1_j2

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lp1_i2
.Lp1done2:

    # Phase 2: F = C * D
    # C[nj x nm] * D[nm x nl] -> F[nj x nl]
    movq    -16(%rbp), %rdi    # nj
    movq    -32(%rbp), %rsi    # nl
    movq    -40(%rbp), %rdx    # nm
    movq    64(%rbp), %r9      # F
    movq    72(%rbp), %r10     # C
    movq    80(%rbp), %r11     # D

    testq   %rdi, %rdi
    jle     .Lp2done
    testq   %rsi, %rsi
    jle     .Lp2done
    testq   %rdx, %rdx
    jle     .Lp2done

    xorl    %eax, %eax         # i = 0
.Lp2_i:
    # C_row = C + i*nm*8
    movq    %rax, %r8
    imulq   %rdx, %r8
    salq    %r8, 3
    leaq    (%r10, %r8), %r8
    movq    %r8, %r13          # C_row

    # F_row = F + i*nl*8
    movq    %rax, %r8
    imulq   %rsi, %r8
    salq    %r8, 3
    leaq    (%r9, %r8), %r8
    movq    %r8, %r14          # F_row

    xorl    %edx, %edx         # j = 0
.Lp2_j:
    # D[q][j] = D + (q*nl + j)*8 = D + j*8 + q*(nl*8)
    movq    %rdx, %r8
    salq    %r8, 3
    leaq    (%r11, %r8), %r8   # &D[0][j]
    movq    %r8, %r12          # D_j_start

    movq    %rsi, %r8
    salq    %r8, 3             # nl*8
    movq    %r8, %r15          # D step

    xorl    %ecx, %ecx         # k/q = 0
    xorpd   %xmm0, %xmm0
.Lp2_k:
    # C[i][q] = *(C_row + q*8)
    movq    %rcx, %r8
    salq    %r8, 3
    leaq    (%r13, %r8), %r8
    movsd   (%r8), %xmm1

    # D[q][j] = *(D_j_start + q*(nl*8))
    movq    %rcx, %r8
    imulq   %r15, %r8
    leaq    (%r12, %r8), %r8
    movsd   (%r8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %rdx, %rcx
    jl      .Lp2_k

    # F[i][j] = acc
    movq    %rdx, %r8
    salq    %r8, 3
    leaq    (%r14, %r8), %r8
    movsd   %xmm0, (%r8)

    incq    %rdx
    cmpq    %rsi, %rdx
    jl      .Lp2_j

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lp2_i
.Lp2done:

    # Phase 3: G = E * F
    # E[ni x nj] * F[nj x nl] -> G[ni x nl]
    movq    -8(%rbp), %rdi     # ni
    movq    -32(%rbp), %rsi    # nl
    movq    -16(%rbp), %rdx    # nj (reduction)
    movq    -48(%rbp), %r9     # E
    movq    64(%rbp), %r10     # F
    movq    88(%rbp), %r11     # G

    testq   %rdi, %rdi
    jle     .Lp3done
    testq   %rsi, %rsi
    jle     .Lp3done
    testq   %rdx, %rdx
    jle     .Lp3done

    xorl    %eax, %eax         # i = 0
.Lp3_i:
    # E_row = E + i*nj*8
    movq    %rax, %r8
    imulq   %rdx, %r8
    salq    %r8, 3
    leaq    (%r9, %r8), %r8
    movq    %r8, %r13          # E_row

    # G_row = G + i*nl*8
    movq    %rax, %r8
    imulq   %rsi, %r8
    salq    %r8, 3
    leaq    (%r11, %r8), %r8
    movq    %r8, %r14          # G_row

    xorl    %edx, %edx         # j = 0
.Lp3_j:
    # F[k][j] = F + (k*nl + j)*8 = F + j*8 + k*(nl*8)
    movq    %rdx, %r8
    salq    %r8, 3
    leaq    (%r10, %r8), %r8   # &F[0][j]
    movq    %r8, %r12          # F_j_start

    movq    %rsi, %r8
    salq    %r8, 3             # nl*8
    movq    %r8, %r15          # F step

    xorl    %ecx, %ecx         # k = 0
    xorpd   %xmm0, %xmm0
.Lp3_k:
    # E[i][k] = *(E_row + k*8)
    movq    %rcx, %r8
    salq    %r8, 3
    leaq    (%r13, %r8), %r8
    movsd   (%r8), %xmm1

    # F[k][j] = *(F_j_start + k*(nl*8))
    movq    %rcx, %r8
    imulq   %r15, %r8
    leaq    (%r12, %r8), %r8
    movsd   (%r8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %rdx, %rcx
    jl      .Lp3_k

    # G[i][j] = acc
    movq    %rdx, %r8
    salq    %r8, 3
    leaq    (%r14, %r8), %r8
    movsd   %xmm0, (%r8)

    incq    %rdx
    cmpq    %rsi, %rdx
    jl      .Lp3_j

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lp3_i
.Lp3done:

    # Epilogue
    addq    $8, %rsp
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size mm3, .-mm3
