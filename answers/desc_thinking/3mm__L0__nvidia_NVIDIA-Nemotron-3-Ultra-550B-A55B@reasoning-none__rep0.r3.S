.section .text
.global mm3
.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V AMD64 calling convention:
# RDI = ni, RSI = nj, RDX = nk, RCX = nl, R8 = nm, R9 = E
# Stack (after prologue pushes, 6 registers * 8 = 48 bytes):
#   48(%rsp) = A
#   56(%rsp) = B
#   64(%rsp) = F
#   72(%rsp) = C
#   80(%rsp) = D
#   88(%rsp) = G

mm3:
    # Prologue: save non-volatile registers (RBX, RBP, R12-R15)
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments into non-volatile registers
    # After 6 pushes, RSP is 48 bytes lower than entry.
    # Arguments are at positive offsets from current RSP.
    movq    48(%rsp), %r12     # A
    movq    56(%rsp), %r13     # B
    movq    64(%rsp), %r14     # F
    movq    72(%rsp), %r15     # C
    movq    80(%rsp), %rbp     # D
    movq    88(%rsp), %rbx     # G

    # Spill sizes and E to stack frame
    subq    $48, %rsp
    movq    %rdi, 0(%rsp)      # ni
    movq    %rsi, 8(%rsp)      # nj
    movq    %rdx, 16(%rsp)     # nk
    movq    %rcx, 24(%rsp)     # nl
    movq    %r8,  32(%rsp)     # nm
    movq    %r9,  40(%rsp)     # E

    # ------------------------------------------------------------
    # Phase 1: E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # Loop order: i, k, j (vectorized inner j loop)
    # ------------------------------------------------------------
    movq    0(%rsp), %rdi      # ni
    testq   %rdi, %rdi
    je      phase2

    xorq    %r9, %r9           # i = 0
.L_i_loop:
    # Zero row i of E (length nj)
    movq    8(%rsp), %rsi      # nj
    movq    40(%rsp), %r10     # E base
    movq    %r9, %rax
    imulq   %rsi, %rax         # i * nj
    leaq    (%r10,%rax,8), %r10# r10 = &E[i*nj]
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %rcx
    xorq    %rax, %rax
.L_zero_e_vec:
    cmpq    $4, %rcx
    jl      .L_zero_e_scalar
    vmovupd %ymm0, (%r10,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    jmp     .L_zero_e_vec
.L_zero_e_scalar:
    testq   %rcx, %rcx
    je      .L_zero_e_done
    movq    $0, (%r10,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jmp     .L_zero_e_scalar
.L_zero_e_done:

    # k loop
    movq    16(%rsp), %rcx     # nk
    xorq    %r11, %r11         # k = 0
.L_k_loop:
    # Load A[i*nk + k] and broadcast
    movq    %r12, %rax         # A base
    movq    %r9, %rsi          # i
    imulq   %rcx, %rsi         # i * nk
    addq    %r11, %rsi         # i*nk + k
    movsd   (%rax,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized j loop
    movq    8(%rsp), %rsi      # nj
    movq    %r13, %rax         # B base
    movq    %r11, %rdx         # k
    imulq   %rsi, %rdx         # k * nj
    movq    40(%rsp), %r10     # E base
    movq    %r9, %r8
    imulq   %rsi, %r8          # i * nj
    addq    %rdx, %rax         # &B[k*nj]
    leaq    (%r10,%r8,8), %r10 # &E[i*nj]
    xorq    %r8, %r8           # j = 0
.L_j_vec_loop:
    cmpq    %rsi, %r8
    jge     .L_j_vec_done
    vmovupd (%rax,%r8,8), %ymm2
    vmovupd (%r10,%r8,8), %ymm3
    vfmadd231pd %ymm2, %ymm1, %ymm3
    vmovupd %ymm3, (%r10,%r8,8)
    addq    $4, %r8
    jmp     .L_j_vec_loop
.L_j_vec_done:
    # Scalar remainder
    subq    %rsi, %r8
    negq    %r8                # r8 = remaining elements (0..3)
    jz      .L_k_next
    leaq    (%rax,%r8,8), %rax
    leaq    (%r10,%r8,8), %r10
.L_j_scalar_loop:
    movsd   (%rax), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%r10), %xmm2
    movsd   %xmm2, (%r10)
    addq    $8, %rax
    addq    $8, %r10
    decq    %r8
    jnz     .L_j_scalar_loop

.L_k_next:
    incq    %r11
    cmpq    %rcx, %r11
    jl      .L_k_loop

    incq    %r9
    cmpq    %rdi, %r9
    jl      .L_i_loop

phase2:
    # ------------------------------------------------------------
    # Phase 2: F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # ------------------------------------------------------------
    movq    8(%rsp), %rdi      # nj
    testq   %rdi, %rdi
    je      phase3

    xorq    %r9, %r9           # i = 0
.L_i2_loop:
    # Zero row i of F
    movq    24(%rsp), %rsi     # nl
    movq    %r14, %r10         # F base
    movq    %r9, %rax
    imulq   %rsi, %rax
    leaq    (%r10,%rax,8), %r10
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %rcx
    xorq    %rax, %rax
.L_zero_f_vec:
    cmpq    $4, %rcx
    jl      .L_zero_f_scalar
    vmovupd %ymm0, (%r10,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    jmp     .L_zero_f_vec
.L_zero_f_scalar:
    testq   %rcx, %rcx
    je      .L_zero_f_done
    movq    $0, (%r10,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jmp     .L_zero_f_scalar
.L_zero_f_done:

    movq    32(%rsp), %rcx     # nm
    xorq    %r11, %r11         # k = 0
.L_k2_loop:
    # Load C[i*nm + k]
    movq    %r15, %rax         # C base
    movq    %r9, %rsi
    imulq   %rcx, %rsi
    addq    %r11, %rsi
    movsd   (%rax,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized j loop
    movq    24(%rsp), %rsi     # nl
    movq    %rbp, %rax         # D base
    movq    %r11, %rdx
    imulq   %rsi, %rdx         # k * nl
    movq    %r14, %r10         # F base
    movq    %r9, %r8
    imulq   %rsi, %r8
    addq    %rdx, %rax         # &D[k*nl]
    leaq    (%r10,%r8,8), %r10 # &F[i*nl]
    xorq    %r8, %r8
.L_j2_vec_loop:
    cmpq    %rsi, %r8
    jge     .L_j2_vec_done
    vmovupd (%rax,%r8,8), %ymm2
    vmovupd (%r10,%r8,8), %ymm3
    vfmadd231pd %ymm2, %ymm1, %ymm3
    vmovupd %ymm3, (%r10,%r8,8)
    addq    $4, %r8
    jmp     .L_j2_vec_loop
.L_j2_vec_done:
    subq    %rsi, %r8
    negq    %r8
    jz      .L_k2_next
    leaq    (%rax,%r8,8), %rax
    leaq    (%r10,%r8,8), %r10
.L_j2_scalar_loop:
    movsd   (%rax), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%r10), %xmm2
    movsd   %xmm2, (%r10)
    addq    $8, %rax
    addq    $8, %r10
    decq    %r8
    jnz     .L_j2_scalar_loop

.L_k2_next:
    incq    %r11
    cmpq    %rcx, %r11
    jl      .L_k2_loop

    incq    %r9
    cmpq    %rdi, %r9
    jl      .L_i2_loop

phase3:
    # ------------------------------------------------------------
    # Phase 3: G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    # ------------------------------------------------------------
    movq    0(%rsp), %rdi      # ni
    testq   %rdi, %rdi
    je      .L_epilogue

    xorq    %r9, %r9           # i = 0
.L_i3_loop:
    # Zero row i of G
    movq    24(%rsp), %rsi     # nl
    movq    %rbx, %r10         # G base
    movq    %r9, %rax
    imulq   %rsi, %rax
    leaq    (%r10,%rax,8), %r10
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %rcx
    xorq    %rax, %rax
.L_zero_g_vec:
    cmpq    $4, %rcx
    jl      .L_zero_g_scalar
    vmovupd %ymm0, (%r10,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    jmp     .L_zero_g_vec
.L_zero_g_scalar:
    testq   %rcx, %rcx
    je      .L_zero_g_done
    movq    $0, (%r10,%rax,8)
    addq    $1, %rax
    decq    %rcx
    jmp     .L_zero_g_scalar
.L_zero_g_done:

    movq    8(%rsp), %rcx      # nj
    xorq    %r11, %r11         # k = 0
.L_k3_loop:
    # Load E[i*nj + k]
    movq    40(%rsp), %rax     # E base
    movq    %r9, %rsi
    imulq   %rcx, %rsi
    addq    %r11, %rsi
    movsd   (%rax,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized j loop
    movq    24(%rsp), %rsi     # nl
    movq    %r14, %rax         # F base
    movq    %r11, %rdx
    imulq   %rsi, %rdx         # k * nl
    movq    %rbx, %r10         # G base
    movq    %r9, %r8
    imulq   %rsi, %r8
    addq    %rdx, %rax         # &F[k*nl]
    leaq    (%r10,%r8,8), %r10 # &G[i*nl]
    xorq    %r8, %r8
.L_j3_vec_loop:
    cmpq    %rsi, %r8
    jge     .L_j3_vec_done
    vmovupd (%rax,%r8,8), %ymm2
    vmovupd (%r10,%r8,8), %ymm3
    vfmadd231pd %ymm2, %ymm1, %ymm3
    vmovupd %ymm3, (%r10,%r8,8)
    addq    $4, %r8
    jmp     .L_j3_vec_loop
.L_j3_vec_done:
    subq    %rsi, %r8
    negq    %r8
    jz      .L_k3_next
    leaq    (%rax,%r8,8), %rax
    leaq    (%r10,%r8,8), %r10
.L_j3_scalar_loop:
    movsd   (%rax), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%r10), %xmm2
    movsd   %xmm2, (%r10)
    addq    $8, %rax
    addq    $8, %r10
    decq    %r8
    jnz     .L_j3_scalar_loop

.L_k3_next:
    incq    %r11
    cmpq    %rcx, %r11
    jl      .L_k3_loop

    incq    %r9
    cmpq    %rdi, %r9
    jl      .L_i3_loop

.L_epilogue:
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
