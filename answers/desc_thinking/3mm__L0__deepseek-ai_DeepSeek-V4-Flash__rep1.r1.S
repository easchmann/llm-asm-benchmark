    .text
    .globl mm3

# void mm3(long ni, long nj, long nk, long nl, long nm,
#         double *E, const double *A, const double *B, 
#         double *F, const double *C, const double *D, double *G)
# 
# Arguments:
# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm
# r9 = E, 8(%rsp) = A, 16(%rsp) = B
# 24(%rsp) = F, 32(%rsp) = C, 40(%rsp) = D, 48(%rsp) = G

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save arguments to stack (using correct offets)
    movq    %rdi, -8(%rbp)     # ni
    movq    %rsi, -16(%rbp)    # nj
    movq    %rdx, -24(%rbp)    # nk
    movq    %rcx, -32(%rbp)    # nl
    movq    %r8, -40(%rbp)     # nm
    movq    %r9, -48(%rbp)     # E
    movq    56(%rbp), %rax     # A (offset 8+48)
    movq    %rax, -56(%rbp)
    movq    64(%rbp), %rax     # B (offset 16+48)
    movq    %rax, -64(%rbp)
    movq    72(%rbp), %rax     # F (offset 24+48)
    movq    %rax, -72(%rbp)
    movq    80(%rbp), %rax     # C (offset 32+48)
    movq    %rax, -80(%rbp)
    movq    88(%rbp), %rax     # D (offset 40+48)
    movq    %rax, -88(%rbp)
    movq    96(%rbp), %rax     # G (offset 48+48)
    movq    %rax, -96(%rbp)

    # First matrix multiplication: E = A * B (ni x nk times nk x nj)
    movq    -8(%rbp), %r12      # r12 = ni
    xorq    %r13, %r13          # r13 = i = 0
.L1_outer:
    cmpq    %r12, %r13
    jge     .L1_done
    movq    -16(%rbp), %r14     # r14 = nj
    xorq    %r15, %r15          # r15 = j = 0
.L1_inner:
    cmpq    %r14, %r15
    jge     .L1_inner_done

    # Compute E[i*nj + j] = 0.0 first
    movq    -48(%rbp), %rax     # E base
    movq    -16(%rbp), %rcx     # nj
    imulq   %r13, %rcx          # i*nj
    addq    %r15, %rcx          # + j
    leaq    (%rax,%rcx,8), %r10 # address of E[i*nj+j]

    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)       # store 0.0

    # Dot product loop over k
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

    # Second matrix multiplication: F = C * D (nj x nm times nm x nl)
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

    # Compute F[i*nl + j] = 0.0
    movq    -72(%rbp), %rax     # F base
    movq    -32(%rbp), %rcx     # nl
    imulq   %r13, %rcx          # i*nl
    addq    %r15, %rcx          # + j
    leaq    (%rax,%rcx,8), %r10

    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)

    # Dot product over k (nm)
    movq    -40(%rbp), %r11     # nm
    xorq    %rbx, %rbx          # k = 0
    vxorpd  %xmm1, %xmm1, %xmm1

.L2_dot:
    cmpq    %r11, %rbx
    jge     .L2_dot_done

    # Load C[i*nm + k]
    movq    -80(%rbp), %rax
    movq    -40(%rbp), %rcx
    imulq   %r13, %rcx
    addq    %rbx, %rcx
    vmovsd  (%rax,%rcx,8), %xmm2

    # Load D[k*nl + j]
    movq    -88(%rbp), %rax
    movq    -32(%rbp), %rcx
    imulq   %rbx, %rcx
    addq    %r15, %rcx
    vmovsd  (%rax,%rcx,8), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm1

    incq    %rbx
    jmp     .L2_dot
.L2_dot_done:
    vmovsd  %xmm1, (%r10)

    incq    %r15
    jmp     .L2_inner
.L2_inner_done:
    incq    %r13
    jmp     .L2_outer
.L2_done:

    # Third matrix multiplication: G = E * F (ni x nj times nj x nl)
    movq    -8(%rbp), %r12      # ni
    xorq    %r13, %r13          # i = 0
.L3_outer:
    cmpq    %r12, %r13
    jge     .L3_done
    movq    -32(%rbp), %r14     # nl
    xorq    %r15, %r15          # j = 0
.L3_inner:
    cmpq    %r14, %r15
    jge     .L3_inner_done

    # Compute G[i*nl + j] = 0.0
    movq    -96(%rbp), %rax     # G base
    movq    -32(%rbp), %rcx     # nl
    imulq   %r13, %rcx
    addq    %r15, %rcx
    leaq    (%rax,%rcx,8), %r10

    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)

    # Dot product over k (nj)
    movq    -16(%rbp), %r11     # nj
    xorq    %rbx, %rbx          # k = 0
    vxorpd  %xmm1, %xmm1, %xmm1

.L3_dot:
    cmpq    %r11, %rbx
    jge     .L3_dot_done

    # Load E[i*nj + k]
    movq    -48(%rbp), %rax
    movq    -16(%rbp), %rcx
    imulq   %r13, %rcx
    addq    %rbx, %rcx
    vmovsd  (%rax,%rcx,8), %xmm2

    # Load F[k*nl + j]
    movq    -72(%rbp), %rax
    movq    -32(%rbp), %rcx
    imulq   %rbx, %rcx
    addq    %r15, %rcx
    vmovsd  (%rax,%rcx,8), %xmm3

    vfmadd231sd %xmm2, %xmm3, %xmm1

    incq    %rbx
    jmp     .L3_dot
.L3_dot_done:
    vmovsd  %xmm1, (%r10)

    incq    %r15
    jmp     .L3_inner
.L3_inner_done:
    incq    %r13
    jmp     .L3_outer
.L3_done:

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
