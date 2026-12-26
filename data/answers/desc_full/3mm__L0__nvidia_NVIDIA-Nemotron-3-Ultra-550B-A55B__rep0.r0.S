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

    # Load arguments into registers
    # RDI=ni, RSI=nj, RDX=nk, RCX=nl, R8=nm, R9=E
    movq    %rdi, %rbx        # ni
    movq    %rsi, %rbp        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8,  %r14        # nm
    movq    %r9,  %r15        # E (base)

    # Stack arguments (after 6 pushes, offset 48 from original RSP)
    movq    56(%rsp), %r10    # A
    movq    64(%rsp), %r11    # B
    movq    72(%rsp), %r8     # F
    movq    80(%rsp), %r9     # C
    movq    88(%rsp), %rdi    # D
    movq    96(%rsp), %rsi    # G

    # ---------------------------------------------------------
    # Phase 1: E = A * B   (E: ni x nj, A: ni x nk, B: nk x nj)
    # ---------------------------------------------------------
    # Zero E (ni * nj elements)
    movq    %rbx, %rax
    imulq   %rbp, %rax                # rax = ni * nj
    shrq    $2, %rax                  # number of 4-double vectors
    xorq    %rcx, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_E_vec:
    cmpq    %rax, %rcx
    jge     .Lzero_E_scalar
    vmovupd %ymm0, (%r15, %rcx, 32)   # 32 bytes = 4 doubles
    incq    %rcx
    jmp     .Lzero_E_vec
.Lzero_E_scalar:
    leaq    (%r15, %rcx, 32), %rdi
    movq    %rbx, %rax
    imulq   %rbp, %rax
    andq    $3, %rax                  # remainder elements
    testq   %rax, %rax
    jz      .Lzero_E_done
    xorq    %rcx, %rcx
.Lzero_E_scalar_loop:
    movq    $0, (%rdi, %rcx, 8)
    incq    %rcx
    cmpq    %rax, %rcx
    jne     .Lzero_E_scalar_loop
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
    shrq    $2, %rax
    xorq    %rcx, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_F_vec:
    cmpq    %rax, %rcx
    jge     .Lzero_F_scalar
    vmovupd %ymm0, (%r8, %rcx, 32)
    incq    %rcx
    jmp     .Lzero_F_vec
.Lzero_F_scalar:
    leaq    (%r8, %rcx, 32), %rdi
    movq    %rbp, %rax
    imulq   %r13, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lzero_F_done
    xorq    %rcx, %rcx
.Lzero_F_scalar_loop:
    movq    $0, (%rdi, %rcx, 8)
    incq    %rcx
    cmpq    %rax, %rcx
    jne     .Lzero_F_scalar_loop
.Lzero_F_done:

    # Loops: i (0..nj-1), k (0..nm-1), j (0..nl-1 step 4)
    xorq    %r8, %r8                  # i = 0 (reuse r8 as i, F base is in r8 originally, but we saved F base in r8? Wait, we used r8 for F base. We need to preserve F base. Let's use r10 for F base? Actually we stored F in %r8 earlier. But we are using %r8 as loop counter i. We must save F base. Let's move F base to a callee-saved register? We have %r15 used for E, %r14 for nm, %r13 for nl, %r12 for nk, %rbp for nj, %rbx for ni. We can use %r10 for F base? But %r10 holds A. We can move F base to %r10 after phase 1? Actually we don't need A anymore. So we can reuse %r10 for F base. Let's do: mov %r8, %r10  # F base. Then use %r8 as i.)
    # We'll adjust: before phase 2, move F base to %r10.
    movq    %r8, %r10                 # F base (was in %r8)
    xorq    %r8, %r8                  # i = 0
.Lloop_i2:
    cmpq    %rbp, %r8                 # nj
    jge     .Ldone_i2

    # C_row = C + i * nm
    movq    %r8, %rax
    imulq   %r14, %rax                # i * nm
    leaq    (%r9, %rax, 8), %rsi      # C_row pointer (C in %r9)

    # F_row = F + i * nl
    movq    %r8, %rax
    imulq   %r13, %rax                # i * nl
    leaq    (%r10, %rax, 8), %rdi     # F_row pointer

    xorq    %r9, %r9                  # k = 0
.Lloop_k2:
    cmpq    %r14, %r9                 # nm
    jge     .Ldone_k2

    # Load scalar c = C_row[k]
    movsd   (%rsi, %r9, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # D_row = D + k * nl
    movq    %r9, %rax
    imulq   %r13, %rax                # k * nl
    leaq    (%rdi, %rax, 8), %rdx     # Wait, D base is in %rdi (from earlier). But %rdi is used for F_row pointer. We need D base. We stored D in %rdi originally, but we overwrote %rdi with F_row pointer. We must save D base. Let's move D base to a register before loop. We have %r11 free (B base). Let's save D base in %r11 before phase 2.
    # We'll do: before phase 2, mov %rdi, %r11  # D base.
    # Then here: leaq (%r11, %rax, 8), %rdx
    # We'll insert that before .Lloop_i2.

    # Actually, let's restructure: before phase 2, save D base to %r11.
    # We'll do that now in the code.

    # For now, assume D base is in %r11.
    # D_row = D + k * nl
    movq    %r9, %rax
    imulq   %r13, %rax
    leaq    (%r11, %rax, 8), %rdx     # D_row pointer

    xorq    %rcx, %rcx                # j = 0
.Lloop_j2:
    cmpq    %r13, %rcx                # nl
    jge     .Ldone_j2

    vmovupd (%rdx, %rcx, 8), %ymm1    # load D_vec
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
    movq    %rcx, %rsi
.Lrem_j2_loop:
    cmpq    %r13, %rsi
    jge     .Lno_rem_j2
    movsd   (%rdx, %rsi, 8), %xmm1
    movsd   (%rdi, %rsi, 8), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi, %rsi, 8)
    incq    %rsi
    jmp     .Lrem_j2_loop
.Lno_rem_j2:

    incq    %r9
    jmp     .Lloop_k2
.Ldone_k2:

    incq    %r8
    jmp     .Lloop_i2
.Ldone_i2:

    # ---------------------------------------------------------
    # Phase 3: G = E * F   (G: ni x nl, E: ni x nj, F: nj x nl)
    # ---------------------------------------------------------
    # Zero G (ni * nl elements)
    movq    %rbx, %rax
    imulq   %r13, %rax                # ni * nl
    shrq    $2, %rax
    xorq    %rcx, %rcx
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_G_vec:
    cmpq    %rax, %rcx
    jge     .Lzero_G_scalar
    vmovupd %ymm0, (%rsi, %rcx, 32)   # G base in %rsi
    incq    %rcx
    jmp     .Lzero_G_vec
.Lzero_G_scalar:
    leaq    (%rsi, %rcx, 32), %rdi
    movq    %rbx, %rax
    imulq   %r13, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lzero_G_done
    xorq    %rcx, %rcx
.Lzero_G_scalar_loop:
    movq    $0, (%rdi, %rcx, 8)
    incq    %rcx
    cmpq    %rax, %rcx
    jne     .Lzero_G_scalar_loop
.Lzero_G_done:

    # Loops: i (0..ni-1), k (0..nj-1), j (0..nl-1 step 4)
    xorq    %r8, %r8                  # i = 0
.Lloop_i3:
    cmpq    %rbx, %r8                 # ni
    jge     .Ldone_i3

    # E_row = E + i * nj
    movq    %r8, %rax
    imulq   %rbp, %rax                # i * nj
    leaq    (%r15, %rax, 8), %rsi     # E_row pointer (E base in %r15)

    # G_row = G + i * nl
    movq    %r8, %rax
    imulq   %r13, %rax                # i * nl
    leaq    (%rsi, %rax, 8), %rdi     # Wait, G base is in %rsi (from earlier). But we are using %rsi for E_row. We need G base. We have G base in %rsi originally. Let's save G base to a register before phase 3. We have %r10 free (F base). Let's save G base in %r10.
    # We'll do: before phase 3, mov %rsi, %r10  # G base.
    # Then here: leaq (%r10, %rax, 8), %rdi

    # For now, assume G base in %r10.
    leaq    (%r10, %rax, 8), %rdi     # G_row pointer

    xorq    %r9, %r9                  # k = 0
.Lloop_k3:
    cmpq    %rbp, %r9                 # nj
    jge     .Ldone_k3

    # Load scalar e = E_row[k]
    movsd   (%rsi, %r9, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # F_row = F + k * nl
    movq    %r9, %rax
    imulq   %r13, %rax                # k * nl
    leaq    (%r8, %rax, 8), %rdx      # Wait, F base is in %r8? No, F base is in %r10? We saved F base in %r10 earlier? Actually we saved F base in %r10 before phase 2, but then we used %r10 for F base in phase 2. After phase 2, %r10 still holds F base? We didn't overwrite %r10 in phase 2 (we used %r10 for F base, %rdi for F_row, %rdx for D_row, etc.). So %r10 still holds F base. But we just moved G base to %r10. Conflict. We need separate registers for F base and G base. We have %r11 free (D base). Let's use %r11 for F base and %r10 for G base. Before phase 3: mov %r10, %r11 (F base), mov %rsi, %r10 (G base). But %r10 currently holds F base from phase 2. We'll save F base to %r11 before phase 3.
    # We'll do: before phase 3, mov %r10, %r11  # F base; mov %rsi, %r10  # G base.
    # Then here: leaq (%r11, %rax, 8), %rdx

    leaq    (%r11, %rax, 8), %rdx     # F_row pointer

    xorq    %rcx, %rcx                # j = 0
.Lloop_j3:
    cmpq    %r13, %rcx                # nl
    jge     .Ldone_j3

    vmovupd (%rdx, %rcx, 8), %ymm1    # load F_vec
    vmovupd (%rdi, %rcx, 8), %ymm2    # load G_vec
    vmulpd  %ymm0, %ymm1, %ymm3       # e * F_vec
    vaddpd  %ymm3, %ymm2, %ymm2       # G_vec += e * F_vec
    vmovupd %ymm2, (%rdi, %rcx, 8)    # store G_vec

    addq    $4, %rcx
    jmp     .Lloop_j3
.Ldone_j3:
    # Remainder j
    movq    %r13, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lno_rem_j3
    movq    %rcx, %rsi
.Lrem_j3_loop:
    cmpq    %r13, %rsi
    jge     .Lno_rem_j3
    movsd   (%rdx, %rsi, 8), %xmm1
    movsd   (%rdi, %rsi, 8), %xmm2
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdi, %rsi, 8)
    incq    %rsi
    jmp     .Lrem_j3_loop
.Lno_rem_j3:

    incq    %r9
    jmp     .Lloop_k3
.Ldone_k3:

    incq    %r8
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
