.globl mm3
.type mm3, @function
mm3:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load register arguments (System V ABI)
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    movq    %rdi, %rbx        # ni
    movq    %rsi, %rbp        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8,  %r14        # nm
    movq    %r9,  %r15        # E base pointer

    # Stack arguments (after 6 pushes, RSP+48 = original RSP):
    # 56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F, 80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G

    # ---------------------------------------------------------
    # Phase 1: E = A * B   (E: ni x nj, A: ni x nk, B: nk x nj)
    # ---------------------------------------------------------
    # Zero E (ni * nj elements)
    movq    %rbx, %rax
    imulq   %rbp, %rax                # rax = ni * nj
    testq   %rax, %rax
    jz      .Lphase1_compute
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rax, %rcx
    shrq    $2, %rcx                  # number of 4-double vectors
    xorq    %rdx, %rdx                # element index
1:
    testq   %rcx, %rcx
    jz      2f
    vmovupd %ymm0, (%r15, %rdx, 8)
    addq    $4, %rdx
    decq    %rcx
    jmp     1b
2:
    subq    %rdx, %rax                # remaining doubles
    jz      .Lphase1_compute
3:
    movq    $0, (%r15, %rdx, 8)
    incq    %rdx
    decq    %rax
    jnz     3b

.Lphase1_compute:
    # Load base pointers for this phase
    movq    56(%rsp), %r8             # A base
    movq    64(%rsp), %r9             # B base
    # E base in %r15

    # Precompute nj_rounded = nj & ~3
    movq    %rbp, %r10
    andq    $-4, %r10                 # nj_rounded

    xorq    %rax, %rax                # i = 0
.Lloop_i1:
    cmpq    %rbx, %rax
    jge     .Ldone_i1

    # A_row = A + i * nk
    movq    %rax, %rcx
    imulq   %r12, %rcx                # i * nk
    leaq    (%r8, %rcx, 8), %r11      # A_row pointer (in r11)

    # E_row = E + i * nj
    movq    %rax, %rcx
    imulq   %rbp, %rcx                # i * nj
    leaq    (%r15, %rcx, 8), %r8      # E_row pointer (in r8)

    xorq    %rcx, %rcx                # k = 0
.Lloop_k1:
    cmpq    %r12, %rcx
    jge     .Ldone_k1

    # Load scalar a = A_row[k]
    movsd   (%r11, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0         # broadcast a to all 4 lanes

    # B_row = B + k * nj
    movq    %rcx, %rdx
    imulq   %rbp, %rdx                # k * nj
    leaq    (%r9, %rdx, 8), %r9       # B_row pointer (in r9)

    # Vectorized loop over j (step 4)
    xorq    %rdx, %rdx                # j = 0
.Lloop_j1_vec:
    cmpq    %r10, %rdx
    jge     .Lloop_j1_rem

    vmovupd (%r9, %rdx, 8), %ymm1     # load B_vec
    vmovupd (%r8, %rdx, 8), %ymm2     # load E_vec
    vmulpd  %ymm0, %ymm1, %ymm3       # a * B_vec
    vaddpd  %ymm3, %ymm2, %ymm2       # E_vec += a * B_vec
    vmovupd %ymm2, (%r8, %rdx, 8)     # store E_vec

    addq    $4, %rdx
    jmp     .Lloop_j1_vec
.Lloop_j1_rem:
    cmpq    %rbp, %rdx
    jge     .Ldone_j1
    movsd   (%r9, %rdx, 8), %xmm1
    movsd   (%r8, %rdx, 8), %xmm2
    mulsd   %xmm0, %xmm1              # a * B (low lane of xmm0 holds a)
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8, %rdx, 8)
    incq    %rdx
    jmp     .Lloop_j1_rem
.Ldone_j1:

    incq    %rcx
    jmp     .Lloop_k1
.Ldone_k1:

    incq    %rax
    jmp     .Lloop_i1
.Ldone_i1:

    # ---------------------------------------------------------
    # Phase 2: F = C * D   (F: nj x nl, C: nj x nm, D: nm x nl)
    # ---------------------------------------------------------
    # Load base pointers for this phase
    movq    80(%rsp), %r8             # C base
    movq    88(%rsp), %r9             # D base
    movq    72(%rsp), %r10            # F base

    # Zero F (nj * nl elements)
    movq    %rbp, %rax
    imulq   %r13, %rax                # nj * nl
    testq   %rax, %rax
    jz      .Lphase2_compute
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rax, %rcx
    shrq    $2, %rcx
    xorq    %rdx, %rdx
1:
    testq   %rcx, %rcx
    jz      2f
    vmovupd %ymm0, (%r10, %rdx, 8)
    addq    $4, %rdx
    decq    %rcx
    jmp     1b
2:
    subq    %rdx, %rax
    jz      .Lphase2_compute
3:
    movq    $0, (%r10, %rdx, 8)
    incq    %rdx
    decq    %rax
    jnz     3b

.Lphase2_compute:
    # Precompute nl_rounded = nl & ~3
    movq    %r13, %r11
    andq    $-4, %r11                 # nl_rounded

    xorq    %rax, %rax                # i = 0
.Lloop_i2:
    cmpq    %rbp, %rax                # nj
    jge     .Ldone_i2

    # C_row = C + i * nm
    movq    %rax, %rcx
    imulq   %r14, %rcx                # i * nm
    leaq    (%r8, %rcx, 8), %r12      # C_row pointer (in r12)

    # F_row = F + i * nl
    movq    %rax, %rcx
    imulq   %r13, %rcx                # i * nl
    leaq    (%r10, %rcx, 8), %r8      # F_row pointer (in r8)

    xorq    %rcx, %rcx                # k = 0
.Lloop_k2:
    cmpq    %r14, %rcx                # nm
    jge     .Ldone_k2

    # Load scalar c = C_row[k]
    movsd   (%r12, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # D_row = D + k * nl
    movq    %rcx, %rdx
    imulq   %r13, %rdx                # k * nl
    leaq    (%r9, %rdx, 8), %r9       # D_row pointer (in r9)

    # Vectorized loop over j (step 4)
    xorq    %rdx, %rdx                # j = 0
.Lloop_j2_vec:
    cmpq    %r11, %rdx
    jge     .Lloop_j2_rem

    vmovupd (%r9, %rdx, 8), %ymm1     # load D_vec
    vmovupd (%r8, %rdx, 8), %ymm2     # load F_vec
    vmulpd  %ymm0, %ymm1, %ymm3       # c * D_vec
    vaddpd  %ymm3, %ymm2, %ymm2       # F_vec += c * D_vec
    vmovupd %ymm2, (%r8, %rdx, 8)     # store F_vec

    addq    $4, %rdx
    jmp     .Lloop_j2_vec
.Lloop_j2_rem:
    cmpq    %r13, %rdx
    jge     .Ldone_j2
    movsd   (%r9, %rdx, 8), %xmm1
    movsd   (%r8, %rdx, 8), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r8, %rdx, 8)
    incq    %rdx
    jmp     .Lloop_j2_rem
.Ldone_j2:

    incq    %rcx
    jmp     .Lloop_k2
.Ldone_k2:

    incq    %rax
    jmp     .Lloop_i2
.Ldone_i2:

    # ---------------------------------------------------------
    # Phase 3: G = E * F   (G: ni x nl, E: ni x nj, F: nj x nl)
    # ---------------------------------------------------------
    # Load base pointers for this phase
    # E base in %r15
    movq    72(%rsp), %r8             # F base
    movq    96(%rsp), %r9             # G base

    # Zero G (ni * nl elements)
    movq    %rbx, %rax
    imulq   %r13, %rax                # ni * nl
    testq   %rax, %rax
    jz      .Lphase3_compute
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rax, %rcx
    shrq    $2, %rcx
    xorq    %rdx, %rdx
1:
    testq   %rcx, %rcx
    jz      2f
    vmovupd %ymm0, (%r9, %rdx, 8)
    addq    $4, %rdx
    decq    %rcx
    jmp     1b
2:
    subq    %rdx, %rax
    jz      .Lphase3_compute
3:
    movq    $0, (%r9, %rdx, 8)
    incq    %rdx
    decq    %rax
    jnz     3b

.Lphase3_compute:
    # Precompute nl_rounded = nl & ~3
    movq    %r13, %r10
    andq    $-4, %r10                 # nl_rounded

    xorq    %rax, %rax                # i = 0
.Lloop_i3:
    cmpq    %rbx, %rax                # ni
    jge     .Ldone_i3

    # E_row = E + i * nj
    movq    %rax, %rcx
    imulq   %rbp, %rcx                # i * nj
    leaq    (%r15, %rcx, 8), %r11     # E_row pointer (in r11)

    # G_row = G + i * nl
    movq    %rax, %rcx
    imulq   %r13, %rcx                # i * nl
    leaq    (%r9, %rcx, 8), %r12      # G_row pointer (in r12)

    xorq    %rcx, %rcx                # k = 0
.Lloop_k3:
    cmpq    %rbp, %rcx                # nj
    jge     .Ldone_k3

    # Load scalar e = E_row[k]
    movsd   (%r11, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # F_row = F + k * nl
    movq    %rcx, %rdx
    imulq   %r13, %rdx                # k * nl
    leaq    (%r8, %rdx, 8), %r8       # F_row pointer (in r8)

    # Vectorized loop over j (step 4)
    xorq    %rdx, %rdx                # j = 0
.Lloop_j3_vec:
    cmpq    %r10, %rdx
    jge     .Lloop_j3_rem

    vmovupd (%r8, %rdx, 8), %ymm1     # load F_vec
    vmovupd (%r12, %rdx, 8), %ymm2    # load G_vec
    vmulpd  %ymm0, %ymm1, %ymm3       # e * F_vec
    vaddpd  %ymm3, %ymm2, %ymm2       # G_vec += e * F_vec
    vmovupd %ymm2, (%r12, %rdx, 8)    # store G_vec

    addq    $4, %rdx
    jmp     .Lloop_j3_vec
.Lloop_j3_rem:
    cmpq    %r13, %rdx
    jge     .Ldone_j3
    movsd   (%r8, %rdx, 8), %xmm1
    movsd   (%r12, %rdx, 8), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r12, %rdx, 8)
    incq    %rdx
    jmp     .Lloop_j3_rem
.Ldone_j3:

    incq    %rcx
    jmp     .Lloop_k3
.Ldone_k3:

    incq    %rax
    jmp     .Lloop_i3
.Ldone_i3:

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
