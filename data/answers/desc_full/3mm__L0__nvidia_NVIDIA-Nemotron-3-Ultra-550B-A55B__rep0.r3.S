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
    movq    %r9,  %r15        # E (base pointer)

    # Load stack arguments: A, B, F, C, D, G at 56,64,72,80,88,96(%rsp)
    movq    56(%rsp), %r8     # A
    movq    64(%rsp), %r9     # B
    movq    72(%rsp), %r10    # F
    movq    80(%rsp), %r11    # C
    movq    88(%rsp), %rdi    # D (use rdi for D base)
    movq    96(%rsp), %rsi    # G (use rsi for G base)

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
    # Multiplication loops: i (0..ni-1), k (0..nk-1), j (0..nj-1)
    xorq    %rax, %rax                # i = 0
.Lloop_i1:
    cmpq    %rbx, %rax
    jge     .Ldone_i1

    # A_row = A + i * nk
    movq    %rax, %rcx
    imulq   %r12, %rcx                # i * nk
    leaq    (%r8, %rcx, 8), %rcx      # A_row pointer (in rcx)

    # E_row = E + i * nj
    movq    %rax, %rdx
    imulq   %rbp, %rdx                # i * nj
    leaq    (%r15, %rdx, 8), %rdx     # E_row pointer (in rdx)

    xorq    %rsi, %rsi                # k = 0
.Lloop_k1:
    cmpq    %r12, %rsi
    jge     .Ldone_k1

    # Load scalar a = A_row[k]
    movsd   (%rcx, %rsi, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0         # broadcast a to all 4 lanes

    # B_row = B + k * nj
    movq    %rsi, %r8
    imulq   %rbp, %r8                 # k * nj
    leaq    (%r9, %r8, 8), %r8        # B_row pointer (in r8)

    # Vectorized loop over j (step 4)
    movq    %rbp, %r9
    andq    $-4, %r9                  # nj_rounded = nj & ~3
    xorq    %rdi, %rdi                # j = 0
.Lloop_j1_vec:
    cmpq    %r9, %rdi
    jge     .Lloop_j1_rem

    vmovupd (%r8, %rdi, 8), %ymm1     # load B_vec
    vmovupd (%rdx, %rdi, 8), %ymm2    # load E_vec
    vmulpd  %ymm0, %ymm1, %ymm3       # a * B_vec
    vaddpd  %ymm3, %ymm2, %ymm2       # E_vec += a * B_vec
    vmovupd %ymm2, (%rdx, %rdi, 8)    # store E_vec

    addq    $4, %rdi
    jmp     .Lloop_j1_vec
.Lloop_j1_rem:
    cmpq    %rbp, %rdi
    jge     .Ldone_j1
    movsd   (%r8, %rdi, 8), %xmm1
    movsd   (%rdx, %rdi, 8), %xmm2
    mulsd   %xmm0, %xmm1              # a * B (low lane of xmm0 holds a)
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx, %rdi, 8)
    incq    %rdi
    jmp     .Lloop_j1_rem
.Ldone_j1:

    incq    %rsi
    jmp     .Lloop_k1
.Ldone_k1:

    incq    %rax
    jmp     .Lloop_i1
.Ldone_i1:

    # ---------------------------------------------------------
    # Phase 2: F = C * D   (F: nj x nl, C: nj x nm, D: nm x nl)
    # F base in %r10, C base in %r11, D base in %rdi
    # ---------------------------------------------------------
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
    # Loops: i (0..nj-1), k (0..nm-1), j (0..nl-1)
    xorq    %rax, %rax                # i = 0
.Lloop_i2:
    cmpq    %rbp, %rax                # nj
    jge     .Ldone_i2

    # C_row = C + i * nm
    movq    %rax, %rcx
    imulq   %r14, %rcx                # i * nm
    leaq    (%r11, %rcx, 8), %rcx     # C_row pointer (in rcx)

    # F_row = F + i * nl
    movq    %rax, %rdx
    imulq   %r13, %rdx                # i * nl
    leaq    (%r10, %rdx, 8), %rdx     # F_row pointer (in rdx)

    xorq    %rsi, %rsi                # k = 0
.Lloop_k2:
    cmpq    %r14, %rsi                # nm
    jge     .Ldone_k2

    # Load scalar c = C_row[k]
    movsd   (%rcx, %rsi, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # D_row = D + k * nl
    movq    %rsi, %r8
    imulq   %r13, %r8                 # k * nl
    leaq    (%rdi, %r8, 8), %r8       # D_row pointer (in r8)

    # Vectorized loop over j (step 4)
    movq    %r13, %r9
    andq    $-4, %r9                  # nl_rounded
    xorq    %rdi, %rdi                # j = 0
.Lloop_j2_vec:
    cmpq    %r9, %rdi
    jge     .Lloop_j2_rem

    vmovupd (%r8, %rdi, 8), %ymm1     # load D_vec
    vmovupd (%rdx, %rdi, 8), %ymm2    # load F_vec
    vmulpd  %ymm0, %ymm1, %ymm3       # c * D_vec
    vaddpd  %ymm3, %ymm2, %ymm2       # F_vec += c * D_vec
    vmovupd %ymm2, (%rdx, %rdi, 8)    # store F_vec

    addq    $4, %rdi
    jmp     .Lloop_j2_vec
.Lloop_j2_rem:
    cmpq    %r13, %rdi
    jge     .Ldone_j2
    movsd   (%r8, %rdi, 8), %xmm1
    movsd   (%rdx, %rdi, 8), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx, %rdi, 8)
    incq    %rdi
    jmp     .Lloop_j2_rem
.Ldone_j2:

    incq    %rsi
    jmp     .Lloop_k2
.Ldone_k2:

    incq    %rax
    jmp     .Lloop_i2
.Ldone_i2:

    # ---------------------------------------------------------
    # Phase 3: G = E * F   (G: ni x nl, E: ni x nj, F: nj x nl)
    # E base in %r15, F base in %r10, G base in %rsi
    # ---------------------------------------------------------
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
    vmovupd %ymm0, (%rsi, %rdx, 8)
    addq    $4, %rdx
    decq    %rcx
    jmp     1b
2:
    subq    %rdx, %rax
    jz      .Lphase3_compute
3:
    movq    $0, (%rsi, %rdx, 8)
    incq    %rdx
    decq    %rax
    jnz     3b

.Lphase3_compute:
    # Loops: i (0..ni-1), k (0..nj-1), j (0..nl-1)
    xorq    %rax, %rax                # i = 0
.Lloop_i3:
    cmpq    %rbx, %rax                # ni
    jge     .Ldone_i3

    # E_row = E + i * nj
    movq    %rax, %rcx
    imulq   %rbp, %rcx                # i * nj
    leaq    (%r15, %rcx, 8), %rcx     # E_row pointer (in rcx)

    # G_row = G + i * nl
    movq    %rax, %rdx
    imulq   %r13, %rdx                # i * nl
    leaq    (%rsi, %rdx, 8), %rdx     # G_row pointer (in rdx)

    xorq    %r8, %r8                  # k = 0
.Lloop_k3:
    cmpq    %rbp, %r8                 # nj
    jge     .Ldone_k3

    # Load scalar e = E_row[k]
    movsd   (%rcx, %r8, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # F_row = F + k * nl
    movq    %r8, %r9
    imulq   %r13, %r9                 # k * nl
    leaq    (%r10, %r9, 8), %r9       # F_row pointer (in r9)

    # Vectorized loop over j (step 4)
    movq    %r13, %r11
    andq    $-4, %r11                 # nl_rounded
    xorq    %rdi, %rdi                # j = 0
.Lloop_j3_vec:
    cmpq    %r11, %rdi
    jge     .Lloop_j3_rem

    vmovupd (%r9, %rdi, 8), %ymm1     # load F_vec
    vmovupd (%rdx, %rdi, 8), %ymm2    # load G_vec
    vmulpd  %ymm0, %ymm1, %ymm3       # e * F_vec
    vaddpd  %ymm3, %ymm2, %ymm2       # G_vec += e * F_vec
    vmovupd %ymm2, (%rdx, %rdi, 8)    # store G_vec

    addq    $4, %rdi
    jmp     .Lloop_j3_vec
.Lloop_j3_rem:
    cmpq    %r13, %rdi
    jge     .Ldone_j3
    movsd   (%r9, %rdi, 8), %xmm1
    movsd   (%rdx, %rdi, 8), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx, %rdi, 8)
    incq    %rdi
    jmp     .Lloop_j3_rem
.Ldone_j3:

    incq    %r8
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
