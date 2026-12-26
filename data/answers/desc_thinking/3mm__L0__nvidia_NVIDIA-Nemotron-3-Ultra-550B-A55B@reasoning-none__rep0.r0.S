.section .text
.global mm3
.type mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)

# System V AMD64 calling convention:
# RDI = ni, RSI = nj, RDX = nk, RCX = nl, R8 = nm, R9 = E
# Stack (relative to RSP after prologue pushes):
#   48(%rsp) = A
#   56(%rsp) = B
#   64(%rsp) = F
#   72(%rsp) = C
#   80(%rsp) = D
#   88(%rsp) = G

# Non-volatile registers we preserve: RBX, RBP, R12-R15
# We'll use them to hold loop bounds and base pointers.

mm3:
    # Prologue: save non-volatile registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments into non-volatile registers
    movq    56(%rsp), %r12     # A
    movq    64(%rsp), %r13     # B
    movq    72(%rsp), %r14     # F
    movq    80(%rsp), %r15     # C
    # We'll keep D and G in stack slots or move later; free up r12-r15 for other uses.
    # Actually, we have 6 stack args, 4 non-volatile regs left (rbx,rbp,r12,r13,r14,r15 = 6).
    # Let's assign:
    movq    88(%rsp), %rbp     # D  (rbp non-volatile)
    movq    96(%rsp), %rbx     # G  (rbx non-volatile)
    # Now we have: r12=A, r13=B, r14=F, r15=C, rbp=D, rbx=G.
    # Sizes: ni in rdi, nj in rsi, nk in rdx, nl in rcx, nm in r8, E in r9.
    # Move sizes to non-volatile for safe keeping across loops:
    movq    %rdi, %rdi         # ni -> keep in rdi (volatile but we can reload)
    movq    %rsi, %rsi         # nj
    movq    %rdx, %rdx         # nk
    movq    %rcx, %rcx         # nl
    movq    %r8,  %r8          # nm
    # We'll just keep them in volatile registers and reload from stack if needed? 
    # Better: save sizes to stack slots to free registers.
    # We have plenty of stack space. Let's spill sizes to stack frame.
    subq    $48, %rsp          # allocate space for 6 sizes
    movq    %rdi, 0(%rsp)      # ni
    movq    %rsi, 8(%rsp)      # nj
    movq    %rdx, 16(%rsp)     # nk
    movq    %rcx, 24(%rsp)     # nl
    movq    %r8,  32(%rsp)     # nm
    movq    %r9,  40(%rsp)     # E
    # Now all args are in memory or non-volatile regs.
    # Registers free: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, plus r12-r15, rbp, rbx.

    # ------------------------------------------------------------
    # Phase 1: E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # Loop order: i, k, j  (so we can vectorize inner j loop)
    # ------------------------------------------------------------
    movq    0(%rsp), %rdi      # ni
    testq   %rdi, %rdi
    je      phase2

    xorq    %r9, %r9           # i = 0
.L_i_loop:
    # Zero row i of E (length nj)
    movq    8(%rsp), %rsi      # nj
    movq    40(%rsp), %r10     # E base
    leaq    (%r10,%r9,8), %r10 # &E[i*nj]  (since r9 = i, but need i*nj)
    # Actually E[i*nj + j] -> base + (i*nj + j)*8.
    # We have i in r9, nj in rsi. Compute row_start = E + i*nj*8.
    movq    %r9, %rax
    imulq   %rsi, %rax         # rax = i*nj
    leaq    (%r10,%rax,8), %r10# r10 = row pointer
    # Zero with AVX2 (ymm, 4 doubles)
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %rcx         # rcx = nj
    xorq    %rax, %rax         # j offset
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

    # Inner k loop
    movq    16(%rsp), %rcx     # nk
    xorq    %r11, %r11         # k = 0
.L_k_loop:
    # Load A[i*nk + k] (scalar)
    movq    0(%rsp), %rax      # ni (not needed)
    movq    16(%rsp), %rdx     # nk
    movq    %r12, %rax         # A base
    movq    %r9, %rsi          # i
    imulq   %rdx, %rsi         # i*nk
    addq    %r11, %rsi         # i*nk + k
    movsd   (%rax,%rsi,8), %xmm1   # A_ik
    vbroadcastsd %xmm1, %ymm1      # broadcast to 4 lanes

    # Multiply-add B[k*nj + j] to E[i*nj + j] for j=0..nj-1 step 4
    movq    8(%rsp), %rsi      # nj
    movq    %r13, %rax         # B base
    movq    %r11, %rdx         # k
    imulq   %rsi, %rdx         # k*nj
    movq    40(%rsp), %r10     # E base
    movq    %r9, %r8           # i
    imulq   %rsi, %r8          # i*nj
    addq    %rdx, %r8          # k*nj
    addq    %r8, %rax          # &B[k*nj]
    leaq    (%r10,%r9,8), %r10 # &E[i*nj] (r10 = row start)
    # Actually we need &E[i*nj] + j*8. We'll use r10 as row base, and index j.
    xorq    %r8, %r8           # j = 0
.L_j_vec_loop:
    cmpq    %rsi, %r8
    jge     .L_j_vec_done
    vmovupd (%rax,%r8,8), %ymm2      # load 4 B elements
    vfmadd231pd %ymm1, %ymm2, (%r10,%r8,8)  # E += A_ik * B
    addq    $4, %r8
    cmpq    %rsi, %r8
    jl      .L_j_vec_loop
.L_j_vec_done:
    # Remainder scalar
    movq    %r8, %rdx
    subq    %rsi, %rdx
    negq    %rdx                 # rdx = remaining (0..3)
    jz      .L_k_next
    leaq    (%rax,%r8,8), %rax   # B pointer at remainder
    leaq    (%r10,%r8,8), %r10   # E pointer at remainder
.L_j_scalar_loop:
    movsd   (%rax), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%r10), %xmm2
    movsd   %xmm2, (%r10)
    addq    $8, %rax
    addq    $8, %r10
    decq    %rdx
    jnz     .L_j_scalar_loop

.L_k_next:
    incq    %r11
    cmpq    %rcx, %r11
    jl      .L_k_loop

    # Next i
    incq    %r9
    cmpq    %rdi, %r9
    jl      .L_i_loop

phase2:
    # ------------------------------------------------------------
    # Phase 2: F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # Loop order: i (0..nj-1), k (0..nm-1), j (0..nl-1 step 4)
    # ------------------------------------------------------------
    movq    8(%rsp), %rdi      # nj
    testq   %rdi, %rdi
    je      phase3

    xorq    %r9, %r9           # i = 0
.L_i2_loop:
    # Zero row i of F (length nl)
    movq    24(%rsp), %rsi     # nl
    movq    %r14, %r10         # F base
    movq    %r9, %rax
    imulq   %rsi, %rax         # i*nl
    leaq    (%r10,%rax,8), %r10# row pointer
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
    movq    %r9, %rsi          # i
    imulq   %rcx, %rsi         # i*nm
    addq    %r11, %rsi
    movsd   (%rax,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Multiply-add D[k*nl + j] to F[i*nl + j]
    movq    24(%rsp), %rsi     # nl
    movq    %rbp, %rax         # D base
    movq    %r11, %rdx
    imulq   %rsi, %rdx         # k*nl
    movq    %r14, %r10         # F base
    movq    %r9, %r8
    imulq   %rsi, %r8          # i*nl
    addq    %rdx, %r8
    addq    %r8, %rax          # &D[k*nl]
    leaq    (%r10,%r9,8), %r10 # &F[i*nl]
    xorq    %r8, %r8
.L_j2_vec_loop:
    cmpq    %rsi, %r8
    jge     .L_j2_vec_done
    vmovupd (%rax,%r8,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, (%r10,%r8,8)
    addq    $4, %r8
    cmpq    %rsi, %r8
    jl      .L_j2_vec_loop
.L_j2_vec_done:
    movq    %r8, %rdx
    subq    %rsi, %rdx
    negq    %rdx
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
    decq    %rdx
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
    # Loop order: i (0..ni-1), k (0..nj-1), j (0..nl-1 step 4)
    # ------------------------------------------------------------
    movq    0(%rsp), %rdi      # ni
    testq   %rdi, %rdi
    je      .L_epilogue

    xorq    %r9, %r9           # i = 0
.L_i3_loop:
    # Zero row i of G (length nl)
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
    imulq   %rcx, %rsi         # i*nj
    addq    %r11, %rsi
    movsd   (%rax,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Multiply-add F[k*nl + j] to G[i*nl + j]
    movq    24(%rsp), %rsi     # nl
    movq    %r14, %rax         # F base
    movq    %r11, %rdx
    imulq   %rsi, %rdx         # k*nl
    movq    %rbx, %r10         # G base
    movq    %r9, %r8
    imulq   %rsi, %r8          # i*nl
    addq    %rdx, %r8
    addq    %r8, %rax          # &F[k*nl]
    leaq    (%r10,%r9,8), %r10 # &G[i*nl]
    xorq    %r8, %r8
.L_j3_vec_loop:
    cmpq    %rsi, %r8
    jge     .L_j3_vec_done
    vmovupd (%rax,%r8,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, (%r10,%r8,8)
    addq    $4, %r8
    cmpq    %rsi, %r8
    jl      .L_j3_vec_loop
.L_j3_vec_done:
    movq    %r8, %rdx
    subq    %rsi, %rdx
    negq    %rdx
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
    decq    %rdx
    jnz     .L_j3_scalar_loop

.L_k3_next:
    incq    %r11
    cmpq    %rcx, %r11
    jl      .L_k3_loop

    incq    %r9
    cmpq    %rdi, %r9
    jl      .L_i3_loop

.L_epilogue:
    addq    $48, %rsp          # deallocate stack frame
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
