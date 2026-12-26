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

    # Load register arguments
    movq    %rdi, %rbx        # ni
    movq    %rsi, %rbp        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8,  %r14        # nm
    movq    %r9,  %r15        # E

    # Load stack arguments (after 6 pushes, offset 48 from original RSP)
    movq    56(%rsp), %r10    # A
    movq    64(%rsp), %r11    # B
    movq    72(%rsp), %r8     # F
    movq    80(%rsp), %r9     # C
    movq    88(%rsp), %rdx    # D
    movq    96(%rsp), %rsi    # G

    # ---------------------------------------------------------
    # Phase 1: E = A * B   (E: ni x nj, A: ni x nk, B: nk x nj)
    # ---------------------------------------------------------
    # Zero E (ni * nj elements)
    movq    %rbx, %rax
    imulq   %rbp, %rax                # rax = ni * nj (total doubles)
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

    # Multiplication loops: i (0..ni-1), k (0..nk-1), j (0..nj-1 step 4)
    xorq    %r8, %r8                  # i = 0
.Lloop_i1:
    cmpq    %rbx, %r8
    jge     .Ldone_i1

    # A_row = A + i * nk
    movq    %r8, %rax
    imulq   %r12, %rax                # i * nk
    leaq    (%r10, %rax, 8), %rsi     # A_row pointer

    # E_row = E + i * nj
    movq    %r8, %rax
    imulq   %rbp, %rax                # i * nj
    leaq    (%r15, %rax, 8), %rdi     # E_row pointer

    xorq    %r9, %r9                  # k = 0
.Lloop_k1:
    cmpq    %r12, %r9
    jge     .Ldone_k1

    # Load scalar a = A_row[k]
    movsd   (%rsi, %r9, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0         # broadcast a to all 4 lanes

    # B_row = B + k * nj
    movq    %r9, %rax
    imulq   %rbp, %rax                # k * nj
    leaq    (%r11, %rax, 8), %rdx     # B_row pointer

    xorq    %rcx, %rcx                # j = 0
.Lloop_j1:
    cmpq    %rbp, %rcx
    jge     .Ldone_j1

    vmovupd (%rdx, %rcx, 8), %ymm1    # load B_vec
    vmovupd (%rdi, %rcx, 8), %ymm2    # load E_vec
    vmulpd  %ymm0, %ymm1, %ymm3       # a * B_vec
    vaddpd  %ymm3, %ymm2, %ymm2       # E_vec += a * B_vec
    vmovupd %ymm2, (%rdi, %rcx, 8)    # store E_vec

    addq    $4, %rcx
    jmp     .Lloop_j1
.Ldone_j1:
    # Remainder loop for j (nj % 4)
    movq    %rbp, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lno_rem_j1
    movq    %rcx, %rsi                # current j (multiple of 4)
.Lrem_j1_loop:
    cmpq    %rbp, %rsi
    jge     .Lno_rem_j1
    movsd   (%rdx, %rsi, 8), %xmm1
    movsd   (%rdi, %rsi, 8), %xmm2
    mulsd   %xmm0, %xmm1              # a * B (low lane of xmm0 holds a)
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi, %rsi, 8)
    incq    %rsi
    jmp     .Lrem_j1_loop
.Lno_rem_j1:

    incq    %r9
    jmp     .Lloop_k1
.Ldone_k1:

    incq    %r8
    jmp     .Lloop_i1
.Ldone_i1:

    # ---------------------------------------------------------
    # Phase 2: F = C * D   (F: nj x nl, C: nj x nm, D: nm x nl)
    # ---------------------------------------------------------
    # Zero F (nj * nl elements)
    movq    %rbp, %rax
    imulq   %r13, %rax                # nj * nl
    testq   %rax, %rax
    jz      .Lzero_F_done
    movq    %rax, %rcx
    shrq    $2, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rdx, %rdx
.Lzero_F_vec:
    testq   %rcx, %rcx
    jz      .Lzero_F_rem
    vmovupd %ymm0, (%r8, %rdx, 8)
    addq    $4, %rdx
    decq    %rcx
    jmp     .Lzero_F_vec
.Lzero_F_rem:
    subq    %rdx, %rax
    jz      .Lzero_F_done
.Lzero_F_scalar:
    movq    $0, (%r8, %rdx, 8)
    incq    %rdx
    decq    %rax
    jnz     .Lzero_F_scalar
.Lzero_F_done:

    # Loops: i (0..nj-1), k (0..nm-1), j (0..nl-1 step 4)
    # We no longer need A (r10) and B (r11). Use r10 for i, r11 for k.
    xorq    %r10, %r10                # i = 0
.Lloop_i2:
    cmpq    %rbp, %r10                # nj
    jge     .Ldone_i2

    # C_row = C + i * nm
    movq    %r10, %rax
    imulq   %r14, %rax                # i * nm
    leaq    (%r9, %rax, 8), %rsi      # C_row pointer (C in r9)

    # F_row = F + i * nl
    movq    %r10, %rax
    imulq   %r13, %rax                # i * nl
    leaq    (%r8, %rax, 8), %rdi      # F_row pointer (F in r8)

    xorq    %r11, %r11                # k = 0
.Lloop_k2:
    cmpq    %r14, %r11                # nm
    jge     .Ldone_k2

    # Load scalar c = C_row[k]
    movsd   (%rsi, %r11, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # D_row = D + k * nl
    movq    %r11, %rax
    imulq   %r13, %rax                # k * nl
    leaq    (%rdx, %rax, 8), %rsi     # D_row pointer (D in rdx) -- reuse rsi

    xorq    %rcx, %rcx                # j = 0
.Lloop_j2:
    cmpq    %r13, %rcx                # nl
    jge     .Ldone_j2

    vmovupd (%rsi, %rcx, 8), %ymm1    # load D_vec
    vmovupd (%rdi, %rcx, 8), %ymm2    # load F_vec
    vmulpd  %ymm0, %ymm1, %ymm3       # c * D_vec
    vaddpd  %ymm3, %ymm2, %ymm2       # F_vec += c * D_vec
    vmovupd %ymm2, (%rdi, %rcx, 8)    # store F_vec

    addq    $4, %rcx
    jmp     .Lloop_j2
.Ldone_j2:
    # Remainder j
    movq    %r13, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lno_rem_j2
    movq    %rcx, %r9                 # reuse r9 as remainder index
.Lrem_j2_loop:
    cmpq    %r13, %r9
    jge     .Lno_rem_j2
    movsd   (%rsi, %r9, 8), %xmm1
    movsd   (%rdi, %r9, 8), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi, %r9, 8)
    incq    %r9
    jmp     .Lrem_j2_loop
.Lno_rem_j2:

    incq    %r11
    jmp     .Lloop_k2
.Ldone_k2:

    incq    %r10
    jmp     .Lloop_i2
.Ldone_i2:

    # ---------------------------------------------------------
    # Phase 3: G = E * F   (G: ni x nl, E: ni x nj, F: nj x nl)
    # ---------------------------------------------------------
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

    # Loops: i (0..ni-1), k (0..nj-1), j (0..nl-1 step 4)
    # Registers: ni=rbx, nj=rbp, nl=r13, E=r15, F=r8, G=rsi
    # Use r10 for i, r11 for k, r9 for F_row, rdi for E_row, rdx for G_row
    xorq    %r10, %r10                # i = 0
.Lloop_i3:
    cmpq    %rbx, %r10                # ni
    jge     .Ldone_i3

    # E_row = E + i * nj
    movq    %r10, %rax
    imulq   %rbp, %rax                # i * nj
    leaq    (%r15, %rax, 8), %rdi     # E_row pointer

    # G_row = G + i * nl
    movq    %r10, %rax
    imulq   %r13, %rax                # i * nl
    leaq    (%rsi, %rax, 8), %rdx     # G_row pointer

    xorq    %r11, %r11                # k = 0
.Lloop_k3:
    cmpq    %rbp, %r11                # nj
    jge     .Ldone_k3

    # Load scalar e = E_row[k]
    movsd   (%rdi, %r11, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # F_row = F + k * nl
    movq    %r11, %rax
    imulq   %r13, %rax                # k * nl
    leaq    (%r8, %rax, 8), %r9       # F_row pointer

    xorq    %rcx, %rcx                # j = 0
.Lloop_j3:
    cmpq    %r13, %rcx                # nl
    jge     .Ldone_j3

    vmovupd (%r9, %rcx, 8), %ymm1     # load F_vec
    vmovupd (%rdx, %rcx, 8), %ymm2    # load G_vec
    vmulpd  %ymm0, %ymm1, %ymm3       # e * F_vec
    vaddpd  %ymm3, %ymm2, %ymm2       # G_vec += e * F_vec
    vmovupd %ymm2, (%rdx, %rcx, 8)    # store G_vec

    addq    $4, %rcx
    jmp     .Lloop_j3
.Ldone_j3:
    # Remainder j
    movq    %r13, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lno_rem_j3
    movq    %rcx, %rsi                # reuse rsi as remainder index
.Lrem_j3_loop:
    cmpq    %r13, %rsi
    jge     .Lno_rem_j3
    movsd   (%r9, %rsi, 8), %xmm1
    movsd   (%rdx, %rsi, 8), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx, %rsi, 8)
    incq    %rsi
    jmp     .Lrem_j3_loop
.Lno_rem_j3:

    incq    %r11
    jmp     .Lloop_k3
.Ldone_k3:

    incq    %r10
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
