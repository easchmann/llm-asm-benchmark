    .text
    .globl mm3

# void mm3(long ni, long nj, long nk, long nl, long nm,
#         double *E, const double *A, const double *B, 
#         double *F, const double *C, const double *D, double *G)
# 
# Arguments:
# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
# r9 = E, 16(%rbp) = A, 24(%rbp) = B
# 32(%rbp) = F, 40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $112, %rsp          # allocate space for 14 local variables (each 8 bytes)

    # Save arguments to local stack slots
    movq    %rdi, -8(%rbp)     # ni
    movq    %rsi, -16(%rbp)    # nj
    movq    %rdx, -24(%rbp)    # nk
    movq    %rcx, -32(%rbp)    # nl
    movq    %r8, -40(%rbp)     # nm
    movq    %r9, -48(%rbp)     # E
    movq    16(%rbp), %rax     # A
    movq    %rax, -56(%rbp)
    movq    24(%rbp), %rax     # B
    movq    %rax, -64(%rbp)
    movq    32(%rbp), %rax     # F
    movq    %rax, -72(%rbp)
    movq    40(%rbp), %rax     # C
    movq    %rax, -80(%rbp)
    movq    48(%rbp), %rax     # D
    movq    %rax, -88(%rbp)
    movq    56(%rbp), %rax     # G
    movq    %rax, -96(%rbp)

    # ============ First multiplication: E = A * B ============
    movq    -8(%rbp), %r12      # r12 = ni
    xorq    %r13, %r13          # i = 0
.L1_outer:
    cmpq    %r12, %r13
    jge     .L1_done
    movq    -16(%rbp), %r14     # r14 = nj
    xorq    %r15, %r15          # j = 0
.L1_inner:
    cmpq    %r14, %r15
    jge     .L1_inner_done

    # Compute address of E[i*nj + j]
    movq    -48(%rbp), %rax     # E base
    movq    -16(%rbp), %rcx     # nj
    imulq   %r13, %rcx          # i*nj
    addq    %r15, %rcx          # + j
    leaq    (%rax,%rcx,8), %r10 # address of E[i*nj+j]

    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)       # E[i*nj+j] = 0.0

    # Dot product loop
    movq    -24(%rbp), %r11     # r11 = nk
    xorq    %rbx, %rbx          # k = 0
    vxorpd  %xmm1, %xmm1, %xmm1 # accumulator = 0.0

.L1_dot:
    cmpq    %r11, %rbx
    jge     .L1_dot_done

    # Load A[i*nk + k]
    movq    -56(%rbp), %rax     # A base
    movq    -24(%rbp), %rcx     # nk
    imulq   %r13, %rcx          # i*nk
    addq    %rbx, %rcx          # + k
    vmovsd  (%rax,%rcx,8), %xmm2

    # Load B[k*nj + j]
    movq    -64(%rbp), %rax     # B base
    movq    -16(%rbp), %rcx     # nj
    imulq   %rbx, %rcx          # k*nj
    addq    %r15, %rcx          # + j
    vmovsd  (%rax,%rcx,8), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm1   # acc += A * B

    incq    %rbx
    jmp     .L1_dot
.L1_dot_done:
    vmovsd  %xmm1, (%r10)       # store result

    incq    %r15
    jmp     .L1_inner
.L1_inner_done:
    incq    %r13
    jmp     .L1_outer
.L1_done:

    # ============ Second multiplication: F = C * D ============
    movq    -16(%rbp), %r12     # r12 = nj
    xorq    %r13, %r13          # i = 0
.L2_outer:
    cmpq    %r12, %r13
    jge     .L2_done
    movq    -32(%rbp), %r14     # r14 = nl
    xorq    %r15, %r15          # j = 0
.L2_inner:
    cmpq    %r14, %r15
    jge     .L2_inner_done

    # Compute address of F[i*nl + j]
    movq    -72(%rbp), %rax     # F base
    movq    -32(%rbp), %rcx     # nl
    imulq   %r13, %rcx          # i*nl
    addq    %r15, %rcx          # + j
    leaq    (%rax,%rcx,8), %r10

    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)       # F[i*nl+j] = 0.0

    # Dot product loop
    movq    -40(%rbp), %r11     # r11 = nm
    xorq    %rbx, %rbx          # k = 0
    vxorpd  %xmm1, %xmm1, %xmm1 # accumulator = 0.0

.L2_dot:
    cmpq    %r11, %rbx
    jge     .L2_dot_done

    # Load C[i*nm + k]
    movq    -80(%rbp), %rax     # C base
    movq    -40(%rbp), %rcx     # nm
    imulq   %r13, %rcx          # i*nm
    addq    %rbx, %rcx          # + k
    vmovsd  (%rax,%rcx,8), %xmm2

    # Load D[k*nl + j]
    movq    -88(%rbp), %rax     # D base
    movq    -32(%rbp), %rcx     # nl
    imulq   %rbx, %rcx          # k*nl
    addq    %r15, %rcx          # + j
    vmovsd  (%rax,%rcx,8), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm1   # acc += C * D

    incq    %rbx
    jmp     .L2_dot
.L2_dot_done:
    vmovsd  %xmm1, (%r10)       # store result

    incq    %r15
    jmp     .L2_inner
.L2_inner_done:
    incq    %r13
    jmp     .L2_outer
.L2_done:

    # ============ Third multiplication: G = E * F ============
    movq    -8(%rbp), %r12      # r12 = ni
    xorq    %r13, %r13          # i = 0
.L3_outer:
    cmpq    %r12, %r13
    jge     .L3_done
    movq    -32(%rbp), %r14     # r14 = nl
    xorq    %r15, %r15          # j = 0
.L3_inner:
    cmpq    %r14, %r15
    jge     .L3_inner_done

    # Compute address of G[i*nl + j]
    movq    -96(%rbp), %rax     # G base
    movq    -32(%rbp), %rcx     # nl
    imulq   %r13, %rcx          # i*nl
    addq    %r15, %rcx          # + j
    leaq    (%rax,%rcx,8), %r10

    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)       # G[i*nl+j] = 0.0

    # Dot product loop
    movq    -16(%rbp), %r11     # r11 = nj
    xorq    %rbx, %rbx          # k = 0
    vxorpd  %xmm1, %xmm1, %xmm1 # accumulator = 0.0

.L3_dot:
    cmpq    %r11, %rbx
    jge     .L3_dot_done

    # Load E[i*nj + k]
    movq    -48(%rbp), %rax     # E base
    movq    -16(%rbp), %rcx     # nj
    imulq   %r13, %rcx          # i*nj
    addq    %rbx, %rcx          # + k
    vmovsd  (%rax,%rcx,8), %xmm2

    # Load F[k*nl + j]
    movq    -72(%rbp), %rax     # F base
    movq    -32(%rbp), %rcx     # nl
    imulq   %rbx, %rcx          # k*nl
    addq    %r15, %rcx          # + j
    vmovsd  (%rax,%rcx,8), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm1   # acc += E * F

    incq    %rbx
    jmp     .L3_dot
.L3_dot_done:
    vmovsd  %xmm1, (%r10)       # store result

    incq    %r15
    jmp     .L3_inner
.L3_inner_done:
    incq    %r13
    jmp     .L3_outer
.L3_done:

    addq    $112, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
