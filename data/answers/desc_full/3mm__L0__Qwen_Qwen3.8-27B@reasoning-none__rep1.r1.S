.text
.globl mm3
.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# SysV: %rdi=ni %rsi=nj %rdx=nk %rcx=nl %r8=nm %r9=E %r10=A %r11=B
# stack[0]=F stack[1]=C stack[2]=D stack[3]=G

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $16, %rsp       # 16-byte alignment padding

    # Load stack args (offsets from rbp):
    # rbp+8 = r15, rbp+16 = r14, rbp+24 = r13, rbp+32 = r12, rbp+40 = rbx
    # rbp+48 = F, rbp+56 = C, rbp+64 = D, rbp+72 = G
    movq    48(%rbp), %rbx     # F
    movq    56(%rbp), %r12     # C
    movq    64(%rbp), %r13     # D
    movq    72(%rbp), %r14     # G

    # Preserve all inputs:
    movq    %rdi, -8(%rbp)     # ni
    movq    %rsi, -16(%rbp)    # nj
    movq    %rdx, -24(%rbp)    # nk
    movq    %rcx, -32(%rbp)    # nl
    movq    %r8,  -40(%rbp)    # nm
    movq    %r9,  -48(%rbp)    # E
    movq    %r10, -56(%rbp)    # A
    movq    %r11, -64(%rbp)    # B

    # Phase 1: E = A * B
    # A[ni x nk] * B[nk x nj] -> E[ni x nj]
    movq    -8(%rbp), %rdi     # ni
    movq    -16(%rbp), %rsi    # nj
    movq    -24(%rbp), %rdx    # nk
    movq    -56(%rbp), %r10    # A
    movq    -64(%rbp), %r11    # B
    movq    -48(%rbp), %r15    # E

    testq   %rdi, %rdi
    jle     .Lp1done
    testq   %rsi, %rsi
    jle     .Lp1done
    testq   %rdx, %rdx
    jle     .Lp1done

    xorl    %eax, %eax         # i = 0
.Lp1_i:
    # Compute base pointers for row i
    movq    %rax, %r8
    imulq   %rdx, %r8          # r8 = i * nk  (A row base)
    movq    %r8, %r14
    movq    %rax, %r8
    imulq   %rsi, %r8          # r8 = i * nj  (E row base)
    movq    %r8, %r13

    xorl    %edx, %edx         # j = 0
.Lp1_j:
    xorl    %ecx, %ecx         # k = 0
    xorpd   %xmm0, %xmm0
.Lp1_k:
    # A[i*nk + k]
    movq    %r14, %r8
    addq    %rcx, %r8          # r8 = i*nk + k
    leaq    (%r10, %r8*8), %r11
    movsd   (%r11), %xmm1

    # B[k*nj + j]
    movq    %rcx, %r8
    imulq   %rsi, %r8         # k * nj
    addq    %rdx, %r8         # + j
    leaq    (%r11, %r8*8), %r11
    movsd   (%r11), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %rdx, %rcx
    jl      .Lp1_k

    # E[i*nj + j] = acc
    movq    %r13, %r8
    addq    %rdx, %r8         # i*nj + j
    leaq    (%r15, %r8*8), %r11
    movsd   %xmm0, (%r11)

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
    movq    %r12, %r12         # C (already)
    movq    %r13, %r13         # D (already)
    movq    %rbx, %rbx         # F (already)

    testq   %rdi, %rdi
    jle     .Lp2done
    testq   %rsi, %rsi
    jle     .Lp2done
    testq   %rdx, %rdx
    jle     .Lp2done

    xorl    %eax, %eax         # i = 0
.Lp2_i:
    movq    %rax, %r8
    imulq   %rdx, %r8          # i * nm  (C row base)
    movq    %r8, %r14
    movq    %rax, %r8
    imulq   %rsi, %r8          # i * nl  (F row base)
    movq    %r8, %r13

    xorl    %edx, %edx         # j = 0
.Lp2_j:
    xorl    %ecx, %ecx         # k = 0
    xorpd   %xmm0, %xmm0
.Lp2_k:
    movq    %r14, %r8
    addq    %rcx, %r8         # i*nm + k
    leaq    (%r12, %r8*8), %r15
    movsd   (%r15), %xmm1   # C

    movq    %rcx, %r8
    imulq   %rsi, %r8         # k * nl
    addq    %rdx, %r8         # + j
    leaq    (%r13, %r8*8), %r15
    movsd   (%r15), %xmm2   # D

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %rdx, %rcx
    jl      .Lp2_k

    movq    %r13, %r8
    addq    %rdx, %r8         # i*nl + j
    leaq    (%rbx, %r8*8), %r15
    movsd   %xmm0, (%r15)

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
    movq    -48(%rbp), %r15    # E
    movq    %rbx, %rbx         # F (already)
    movq    %r14, %r14         # G (already)

    testq   %rdi, %rdi
    jle     .Lp3done
    testq   %rsi, %rsi
    jle     .Lp3done
    testq   %rdx, %rdx
    jle     .Lp3done

    xorl    %eax, %eax         # i = 0
.Lp3_i:
    movq    %rax, %r8
    imulq   %rsi, %r8          # i * nl  (G row base)
    movq    %r8, %r13

    xorl    %edx, %edx         # j = 0
.Lp3_j:
    xorl    %ecx, %ecx         # k = 0
    xorpd   %xmm0, %xmm0
.Lp3_k:
    # E[i*nj + k]
    movq    %rax, %r8
    imulq   %rdx, %r8         # i * nj
    addq    %rcx, %r8         # + k
    leaq    (%r15, %r8*8), %r11
    movsd   (%r11), %xmm1

    # F[k*nl + j]
    movq    %rcx, %r8
    imulq   %rsi, %r8         # k * nl
    addq    %rdx, %r8         # + j
    leaq    (%rbx, %r8*8), %r11
    movsd   (%r11), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %rdx, %rcx
    jl      .Lp3_k

    # G[i*nl + j] = acc
    movq    %r13, %r8
    addq    %rdx, %r8         # i*nl + j
    leaq    (%r14, %r8*8), %r11
    movsd   %xmm0, (%r11)

    incq    %rdx
    cmpq    %rsi, %rdx
    jl      .Lp3_j

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lp3_i
.Lp3done:

    # Epilogue
    addq    $16, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size mm3, .-mm3
