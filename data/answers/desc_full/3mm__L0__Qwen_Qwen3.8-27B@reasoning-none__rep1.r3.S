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
    pushq   %r9
    subq    $8, %rsp           # 16-byte alignment (rsp was 16-aligned at entry, now 16N-8 after pushes, need -8 to get 16N)

    # Load stack args (offsets from rbp):
    # rbp+8  = r15, rbp+16 = r14, rbp+24 = r13, rbp+32 = r12, rbp+40 = rbx
    # rbp+48 = r11, rbp+56 = r10, rbp+64 = r9, rbp+72 = A, rbp+80 = B
    # rbp+88 = F, rbp+96 = C, rbp+104 = D, rbp+112 = G
    movq    72(%rbp), %r10     # A
    movq    80(%rbp), %r11     # B
    movq    88(%rbp), %r12     # F
    movq    96(%rbp), %r13     # C
    movq    104(%rbp), %r14    # D
    movq    112(%rbp), %r15    # G

    # Save inputs:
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
    # %r10 = A, %r11 = B

    testq   %rdi, %rdi
    jle     .Lp1done
    testq   %rsi, %rsi
    jle     .Lp1done
    testq   %rdx, %rdx
    jle     .Lp1done

    xorl    %eax, %eax         # i = 0
.Lp1_i:
    # A_row = A + i*nk*8
    movq    %rax, %r8
    imulq   %rdx, %r8
    shlq    $3, %r8
    leaq    (%r10, %r8), %r8   # r8 = &A[i][0]
    movq    %r8, %r13          # save A_row

    # E_row = E + i*nj*8
    movq    %rax, %r8
    imulq   %rsi, %r8
    shlq    $3, %r8
    leaq    (%r9, %r8), %r8    # r8 = &E[i][0]
    movq    %r8, %r14          # save E_row

    # B_step = nj*8
    movq    %rsi, %r8
    shlq    $3, %r8
    movq    %r8, %rbx          # rbx = nj*8

    xorl    %edx, %edx         # j = 0
.Lp1_j:
    # B_j_start = B + j*8
    movq    %rdx, %r8
    shlq    $3, %r8
    leaq    (%r11, %r8), %r8   # &B[0][j]
    movq    %r8, %r12          # B_j_start

    xorl    %ecx, %ecx         # k = 0
    xorpd   %xmm0, %xmm0
.Lp1_k:
    # A[i][k] = *(A_row + k*8)
    movq    %rcx, %r8
    shlq    $3, %r8
    leaq    (%r13, %r8), %r8
    movsd   (%r8), %xmm1

    # B[k][j] = *(B_j_start + k*(nj*8))
    movq    %rcx, %r8
    imulq   %rbx, %r8
    leaq    (%r12, %r8), %r8
    movsd   (%r8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %rdx, %rcx
    jl      .Lp1_k

    # E[i][j] = acc
    movq    %rdx, %r8
    shlq    $3, %r8
    leaq    (%r14, %r8), %r8
    movsd   %xmm0, (%r8)

    incq    %rdx
    cmpq    %rsi, %rdx
    jl      .Lp1_j

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lp1_i
.Lp1done:

    # Phase 2: F = C * D
    # C[nj x nm] * D[nm x nl] -> F[nj x nl]
    movq    -16(%rbp), %rdi    # nj
    movq    -32(%rbp), %rsi    # nl
    movq    -40(%rbp), %rdx    # nm
    movq    88(%rbp), %r9      # F
    # %r13 = C, %r14 = D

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
    shlq    $3, %r8
    leaq    (%r13, %r8), %r8
    movq    %r8, %r15          # C_row (using r15 temporarily)

    # F_row = F + i*nl*8
    movq    %rax, %r8
    imulq   %rsi, %r8
    shlq    $3, %r8
    leaq    (%r9, %r8), %r8
    movq    %r8, %r13          # F_row (reuse r13)

    # D_step = nl*8
    movq    %rsi, %r8
    shlq    $3, %r8
    movq    %r8, %rbx          # rbx = nl*8

    xorl    %edx, %edx         # j = 0
.Lp2_j:
    # D_j_start = D + j*8
    movq    %rdx, %r8
    shlq    $3, %r8
    leaq    (%r14, %r8), %r8   # &D[0][j]
    movq    %r8, %r12          # D_j_start

    xorl    %ecx, %ecx         # k = 0
    xorpd   %xmm0, %xmm0
.Lp2_k:
    # C[i][k] = *(C_row + k*8)
    movq    %rcx, %r8
    shlq    $3, %r8
    leaq    (%r15, %r8), %r8
    movsd   (%r8), %xmm1

    # D[k][j] = *(D_j_start + k*(nl*8))
    movq    %rcx, %r8
    imulq   %rbx, %r8
    leaq    (%r12, %r8), %r8
    movsd   (%r8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %rdx, %rcx
    jl      .Lp2_k

    # F[i][j] = acc
    movq    %rdx, %r8
    shlq    $3, %r8
    leaq    (%r13, %r8), %r8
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
    movq    88(%rbp), %r10     # F
    movq    112(%rbp), %r11    # G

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
    shlq    $3, %r8
    leaq    (%r9, %r8), %r8
    movq    %r8, %r13          # E_row

    # G_row = G + i*nl*8
    movq    %rax, %r8
    imulq   %rsi, %r8
    shlq    $3, %r8
    leaq    (%r11, %r8), %r8
    movq    %r8, %r14          # G_row

    # F_step = nl*8
    movq    %rsi, %r8
    shlq    $3, %r8
    movq    %r8, %rbx          # rbx = nl*8

    xorl    %edx, %edx         # j = 0
.Lp3_j:
    # F_j_start = F + j*8
    movq    %rdx, %r8
    shlq    $3, %r8
    leaq    (%r10, %r8), %r8   # &F[0][j]
    movq    %r8, %r12          # F_j_start

    xorl    %ecx, %ecx         # k = 0
    xorpd   %xmm0, %xmm0
.Lp3_k:
    # E[i][k] = *(E_row + k*8)
    movq    %rcx, %r8
    shlq    $3, %r8
    leaq    (%r13, %r8), %r8
    movsd   (%r8), %xmm1

    # F[k][j] = *(F_j_start + k*(nl*8))
    movq    %rcx, %r8
    imulq   %rbx, %r8
    leaq    (%r12, %r8), %r8
    movsd   (%r8), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %rdx, %rcx
    jl      .Lp3_k

    # G[i][j] = acc
    movq    %rdx, %r8
    shlq    $3, %r8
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
    popq    %r9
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
