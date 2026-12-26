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
    movq    %rdi, %rbx        # ni
    movq    %rsi, %rbp        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8,  %r14        # nm
    movq    %r9,  %r15        # E

    # ---------------------------------------------------------
    # Phase 1: E = A * B   (E: ni x nj, A: ni x nk, B: nk x nj)
    # ---------------------------------------------------------
    # Load A and B from stack
    movq    56(%rsp), %r10    # A
    movq    64(%rsp), %r11    # B

    # Zero E (ni * nj elements)
    movq    %rbx, %rax
    imulq   %rbp, %rax                # rax = ni * nj
    testq   %rax, %rax
    jz      .Lzero_E_done
    movq    %rax, %rcx
    shrq    $2, %rcx                  # rcx = number of vectors (4 doubles each)
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdx, %rdx                # rdx = double index (multiple of 4)
.Lzero_E_vec:
    testq   %rcx, %rcx
    jz      .Lzero_E_rem
    vmovupd %ymm0, (%r15, %rdx, 8)    # store 4 doubles
    addq    $4, %rdx
    decq    %rcx
    jmp     .Lzero_E_vec
.Lzero_E_rem:
    subq    %rdx, %rax                # rax = remaining doubles
    jz      .Lzero_E_done
.Lzero_E_scalar:
    movq    $0, (%r15, %rdx, 8)
    incq    %rdx
    decq    %rax
    jnz     .Lzero_E_scalar
.Lzero_E_done:

    # Multiplication loops: i (0..ni-1), k (0..nk-1), j (0..nj-1)
    xorq    %rax, %rax                # i = 0
.Lloop_i1:
    cmpq    %rbx, %rax
    jge     .Ldone_i1

    # A_row = A + i * nk
    movq    %rax, %rsi
    imulq   %r12, %rsi                # i * nk
    leaq    (%r10, %rsi, 8), %rsi     # A_row pointer

    # E_row = E + i * nj
    movq    %rax, %rdi
    imulq   %rbp, %rdi                # i * nj
    leaq    (%r15, %rdi, 8), %rdi     # E_row pointer

    xorq    %rcx, %rcx                # k = 0
.Lloop_k1:
    cmpq    %r12, %rcx
    jge     .Ldone_k1

    # Load scalar a = A_row[k]
    movsd   (%rsi, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0         # broadcast a to all 4 lanes

    # B_row = B + k * nj
    movq    %rcx, %r8
    imulq   %rbp, %r8                 # k * nj
    leaq    (%r11, %r8, 8), %r8       # B_row pointer

    # Vectorized loop over j (step 4)
    movq    %rbp, %r9
    andq    $-4, %r9                  # nj_rounded = nj & ~3
    xorq    %rdx, %rdx                # j = 0
.Lloop_j1_vec:
    cmpq    %r9, %rdx
    jge     .Lloop_j1_rem

    vmovupd (%r8, %rdx, 8), %ymm1     # load B_vec
    vmovupd (%rdi, %rdx, 8), %ymm2    # load E_vec
    vmulpd  %ymm0, %ymm1, %ymm3       # a * B_vec
    vaddpd  %ymm3, %ymm2, %ymm2       # E_vec += a * B_vec
    vmovupd %ymm2, (%rdi, %rdx, 8)    # store E_vec

    addq    $4, %rdx
    jmp     .Lloop_j1_vec
.Lloop_j1_rem:
    cmpq    %rbp, %rdx
    jge     .Ldone_j1
    movsd   (%r8, %rdx, 8), %xmm1
    movsd   (%rdi, %rdx, 8), %xmm2
    mulsd   %xmm0, %xmm1              # a * B (low lane of xmm0 holds a)
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi, %rdx, 8)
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
    # Load F, C, D from stack
    movq    72(%rsp), %r8     # F
    movq    80(%rsp), %r9     # C
    movq    88(%rsp), %rdx    # D

    # Zero F (nj * nl elements)
    movq    %rbp, %rax
    imulq   %r13, %rax                # nj * nl
    testq   %rax, %rax
    jz      .Lzero_F_done
    movq    %rax, %rcx
    shrq    $2, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdi, %rdi
.Lzero_F_vec:
    testq   %rcx, %rcx
    jz      .Lzero_F_rem
    vmovupd %ymm0, (%r8, %rdi, 8)
    addq    $4, %rdi
    decq    %rcx
    jmp     .Lzero_F_vec
.Lzero_F_rem:
    subq    %rdi, %rax
    jz      .Lzero_F_done
.Lzero_F_scalar:
    movq    $0, (%r8, %rdi, 8)
    incq    %rdi
    decq    %rax
    jnz     .Lzero_F_scalar
.Lzero_F_done:

    # Loops: i (0..nj-1), k (0..nm-1), j (0..nl-1)
    xorq    %rax, %rax                # i = 0
.Lloop_i2:
    cmpq    %rbp, %rax                # nj
    jge     .Ldone_i2

    # C_row = C + i * nm
    movq    %rax, %rsi
    imulq   %r14, %rsi                # i * nm
    leaq    (%r9, %rsi, 8), %rsi      # C_row pointer (C in r9)

    # F_row = F + i * nl
    movq    %rax, %r10
    imulq   %r13, %r10                # i * nl
    leaq    (%r8, %r10, 8), %r10      # F_row pointer (F in r8)

    xorq    %rcx, %rcx                # k = 0
.Lloop_k2:
    cmpq    %r14, %rcx                # nm
    jge     .Ldone_k2

    # Load scalar c = C_row[k]
    movsd   (%rsi, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # D_row = D + k * nl
    movq    %rcx, %r11
    imulq   %r13, %r11                # k * nl
    leaq    (%rdx, %r11, 8), %r11     # D_row pointer (D in rdx)

    # Vectorized loop over j (step 4)
    movq    %r13, %rsi
    andq    $-4, %rsi                 # nl_rounded
    xorq    %rdi, %rdi                # j = 0
.Lloop_j2_vec:
    cmpq    %rsi, %rdi
    jge     .Lloop_j2_rem

    vmovupd (%r11, %rdi, 8), %ymm1    # load D_vec
    vmovupd (%r10, %rdi, 8), %ymm2    # load F_vec
    vmulpd  %ymm0, %ymm1, %ymm3       # c * D_vec
    vaddpd  %ymm3, %ymm2, %ymm2       # F_vec += c * D_vec
    vmovupd %ymm2, (%r10, %rdi, 8)    # store F_vec

    addq    $4, %rdi
    jmp     .Lloop_j2_vec
.Lloop_j2_rem:
    cmpq    %r13, %rdi
    jge     .Ldone_j2
    movsd   (%r11, %rdi, 8), %xmm1
    movsd   (%r10, %rdi, 8), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r10, %rdi, 8)
    incq    %rdi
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
    # Load F and G from stack (E is in r15)
    movq    72(%rsp), %r8     # F
    movq    96(%rsp), %rsi    # G

    # Zero G (ni * nl elements)
    movq    %rbx, %rax
    imulq   %r13, %rax                # ni * nl
    testq   %rax, %rax
    jz      .Lzero_G_done
    movq    %rax, %rcx
    shrq    $2, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdx, %rdx
.Lzero_G_vec:
    testq   %rcx, %rcx
    jz      .Lzero_G_rem
    vmovupd %ymm0, (%rsi, %rdx, 8)    # G base in rsi
    addq    $4, %rdx
    decq    %rcx
    jmp     .Lzero_G_vec
.Lzero_G_rem:
    subq    %rdx, %rax
    jz      .Lzero_G_done
.Lzero_G_scalar:
    movq    $0, (%rsi, %rdx, 8)
    incq    %rdx
    decq    %rax
    jnz     .Lzero_G_scalar
.Lzero_G_done:

    # Loops: i (0..ni-1), k (0..nj-1), j (0..nl-1)
    xorq    %rax, %rax                # i = 0
.Lloop_i3:
    cmpq    %rbx, %rax                # ni
    jge     .Ldone_i3

    # E_row = E + i * nj
    movq    %rax, %rdi
    imulq   %rbp, %rdi                # i * nj
    leaq    (%r15, %rdi, 8), %rdi     # E_row pointer

    # G_row = G + i * nl
    movq    %rax, %r9
    imulq   %r13, %r9                 # i * nl
    leaq    (%rsi, %r9, 8), %r9       # G_row pointer

    xorq    %rcx, %rcx                # k = 0
.Lloop_k3:
    cmpq    %rbp, %rcx                # nj
    jge     .Ldone_k3

    # Load scalar e = E_row[k]
    movsd   (%rdi, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # F_row = F + k * nl
    movq    %rcx, %r10
    imulq   %r13, %r10                # k * nl
    leaq    (%r8, %r10, 8), %r10      # F_row pointer

    # Vectorized loop over j (step 4)
    movq    %r13, %rdi
    andq    $-4, %rdi                 # nl_rounded
    xorq    %rdx, %rdx                # j = 0
.Lloop_j3_vec:
    cmpq    %rdi, %rdx
    jge     .Lloop_j3_rem

    vmovupd (%r10, %rdx, 8), %ymm1    # load F_vec
    vmovupd (%r9, %rdx, 8), %ymm2     # load G_vec
    vmulpd  %ymm0, %ymm1, %ymm3       # e * F_vec
    vaddpd  %ymm3, %ymm2, %ymm2       # G_vec += e * F_vec
    vmovupd %ymm2, (%r9, %rdx, 8)     # store G_vec

    addq    $4, %rdx
    jmp     .Lloop_j3_vec
.Lloop_j3_rem:
    cmpq    %r13, %rdx
    jge     .Ldone_j3
    movsd   (%r10, %rdx, 8), %xmm1
    movsd   (%r9, %rdx, 8), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r9, %rdx, 8)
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
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
