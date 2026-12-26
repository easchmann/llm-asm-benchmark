.globl mm3
.type mm3,@function
mm3:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (7th to 12th) into registers
    # Stack layout after 6 pushes: rsp -> saved r15, then r14, r13, r12, rbp, rbx
    # Original stack args at 56(%rsp) = A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G
    movq    56(%rsp), %r10    # A
    movq    64(%rsp), %r11    # B
    movq    72(%rsp), %rbx    # F
    movq    80(%rsp), %rbp    # C
    movq    88(%rsp), %r12    # D
    movq    96(%rsp), %r13    # G

    # Registers now:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # r10=A, r11=B, rbx=F, rbp=C, r12=D, r13=G

    # ============================================================
    # First multiplication: A (ni x nk) * B (nk x nj) -> E (ni x nj)
    # ============================================================
    # Save registers needed for later multiplications
    pushq   %rcx            # nl
    pushq   %r8             # nm
    pushq   %rbx            # F
    pushq   %rbp            # C
    pushq   %r12            # D
    pushq   %r13            # G

    # Free registers: rax, rdx, rbx, rbp, r10, r11, r12, r13, r14, r15
    # Keep: rdi=ni, rsi=nj, r9=E
    # Move nk to r15 (common bound), free rdx
    movq    %rdx, %r15
    # Compute strides
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r12            # r12 = nj8
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r13            # r13 = nk8

    # Initialize row pointers
    movq    %r9, %rbp             # Z_row_ptr = E (rbp)
    # X_row_ptr = A (r10)
    xorq    %r14, %r14            # i = 0

.L_i_loop1:
    cmpq    %rdi, %r14
    jge     .L_i_done1

    # Zero Z_row (E row) of length nj
    movq    %rsi, %rax            # cols = nj
    xorq    %r8, %r8              # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_vec1:
    cmpq    %rax, %r8
    jge     .L_zero_scalar1
    vmovupd %ymm0, (%rbp, %r8, 8)
    addq    $4, %r8
    jmp     .L_zero_vec1
.L_zero_scalar1:
    cmpq    %rsi, %r8
    jge     .L_zero_done1
    movq    $0, (%rbp, %r8, 8)
    incq    %r8
    jmp     .L_zero_scalar1
.L_zero_done1:

    # k loop
    xorq    %rdx, %rdx            # k = 0
.L_k_loop1:
    cmpq    %r15, %rdx
    jge     .L_k_done1

    # Load x_val = X_row[k]
    movsd   (%r10, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Y_row = B + k * nj8
    movq    %r11, %rax            # B base
    movq    %rdx, %rbx
    imulq   %r12, %rbx            # rbx = k * nj8
    addq    %rax, %rbx            # rbx = Y_row_ptr

    # j loop vectorized
    xorq    %r8, %r8              # j = 0
.L_j_vec_loop1:
    cmpq    %rsi, %r8
    jge     .L_j_scalar_loop1

    vmovupd (%rbx, %r8, 8), %ymm2      # load Y chunk
    vmovupd (%rbp, %r8, 8), %ymm3      # load Z chunk
    vfmadd231pd %ymm1, %ymm2, %ymm3    # Z += X * Y
    vmovupd %ymm3, (%rbp, %r8, 8)      # store Z chunk

    addq    $4, %r8
    jmp     .L_j_vec_loop1

.L_j_scalar_loop1:
    cmpq    %rsi, %r8
    jge     .L_j_done1
    movsd   (%rbx, %r8, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%rbp, %r8, 8), %xmm2
    movsd   %xmm2, (%rbp, %r8, 8)
    incq    %r8
    jmp     .L_j_scalar_loop1

.L_j_done1:
    incq    %rdx
    jmp     .L_k_loop1

.L_k_done1:
    # Advance row pointers
    addq    %r13, %r10            # X_row += nk8
    addq    %r12, %rbp            # Z_row += nj8
    incq    %r14
    jmp     .L_i_loop1

.L_i_done1:
    # Restore saved registers
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    popq    %r8
    popq    %rcx

    # ============================================================
    # Second multiplication: C (nj x nm) * D (nm x nl) -> F (nj x nl)
    # ============================================================
    # Registers now: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E, rbx=F, rbp=C, r12=D, r13=G
    # We need: rows=nj (rsi), common=nm (r8), cols=nl (rcx), X=C (rbp), Y=D (r12), Z=F (rbx)
    # Preserve for third mult: rdi=ni, rsi=nj, rcx=nl, r9=E, rbx=F, r13=G
    # Move nm to r15 (common bound), free r8
    movq    %r8, %r15
    # Compute strides
    movq    %rcx, %rax
    shlq    $3, %rax
    movq    %rax, %r11            # r11 = nl8
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r8             # r8 = nm8

    # Initialize row pointers
    # X_row_ptr = C (rbp) - we can update rbp directly (C not needed later)
    # Z_row_ptr = F (rbx) but must preserve rbx for third mult -> use rdx for Z_row_ptr
    movq    %rbx, %rdx            # Z_row_ptr = F
    # Y_row_ptr will be computed in r10
    xorq    %r14, %r14            # i = 0

.L_i_loop2:
    cmpq    %rsi, %r14
    jge     .L_i_done2

    # Zero Z_row (F row) of length nl
    movq    %rcx, %rax            # cols = nl
    xorq    %r10, %r10            # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_vec2:
    cmpq    %rax, %r10
    jge     .L_zero_scalar2
    vmovupd %ymm0, (%rdx, %r10, 8)
    addq    $4, %r10
    jmp     .L_zero_vec2
.L_zero_scalar2:
    cmpq    %rcx, %r10
    jge     .L_zero_done2
    movq    $0, (%rdx, %r10, 8)
    incq    %r10
    jmp     .L_zero_scalar2
.L_zero_done2:

    # k loop
    xorq    %r10, %r10            # k = 0 (use r10 as k counter)
.L_k_loop2:
    cmpq    %r15, %r10
    jge     .L_k_done2

    # Load x_val = X_row[k]
    movsd   (%rbp, %r10, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Y_row = D + k * nl8
    movq    %r12, %rax            # D base
    movq    %r10, %rbx
    imulq   %r11, %rbx            # rbx = k * nl8
    addq    %rax, %rbx            # rbx = Y_row_ptr

    # j loop vectorized
    xorq    %rax, %rax            # j = 0
.L_j_vec_loop2:
    cmpq    %rcx, %rax
    jge     .L_j_scalar_loop2

    vmovupd (%rbx, %rax, 8), %ymm2
    vmovupd (%rdx, %rax, 8), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%rdx, %rax, 8)

    addq    $4, %rax
    jmp     .L_j_vec_loop2

.L_j_scalar_loop2:
    cmpq    %rcx, %rax
    jge     .L_j_done2
    movsd   (%rbx, %rax, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%rdx, %rax, 8), %xmm2
    movsd   %xmm2, (%rdx, %rax, 8)
    incq    %rax
    jmp     .L_j_scalar_loop2

.L_j_done2:
    incq    %r10
    jmp     .L_k_loop2

.L_k_done2:
    # Advance row pointers
    addq    %r8, %rbp             # X_row += nm8
    addq    %r11, %rdx            # Z_row += nl8
    incq    %r14
    jmp     .L_i_loop2

.L_i_done2:

    # ============================================================
    # Third multiplication: E (ni x nj) * F (nj x nl) -> G (ni x nl)
    # ============================================================
    # Registers now: rdi=ni, rsi=nj, rcx=nl, r9=E, rbx=F, r13=G (others clobbered)
    # Move nj to r15 (common bound)
    movq    %rsi, %r15
    # Compute strides
    movq    %rcx, %rax
    shlq    $3, %rax
    movq    %rax, %r11            # r11 = nl8
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r8             # r8 = nj8

    # Initialize row pointers
    # X_row_ptr = E (r9) - can update r9 directly
    # Z_row_ptr = G (r13) - can update r13 directly
    # Y_row_ptr will be computed in r10
    xorq    %r14, %r14            # i = 0

.L_i_loop3:
    cmpq    %rdi, %r14
    jge     .L_i_done3

    # Zero Z_row (G row) of length nl
    movq    %rcx, %rax            # cols = nl
    xorq    %rdx, %rdx            # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_vec3:
    cmpq    %rax, %rdx
    jge     .L_zero_scalar3
    vmovupd %ymm0, (%r13, %rdx, 8)
    addq    $4, %rdx
    jmp     .L_zero_vec3
.L_zero_scalar3:
    cmpq    %rcx, %rdx
    jge     .L_zero_done3
    movq    $0, (%r13, %rdx, 8)
    incq    %rdx
    jmp     .L_zero_scalar3
.L_zero_done3:

    # k loop
    xorq    %rdx, %rdx            # k = 0
.L_k_loop3:
    cmpq    %r15, %rdx
    jge     .L_k_done3

    # Load x_val = X_row[k]
    movsd   (%r9, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Y_row = F + k * nl8
    movq    %rbx, %rax            # F base
    movq    %rdx, %r10
    imulq   %r11, %r10            # r10 = k * nl8
    addq    %rax, %r10            # r10 = Y_row_ptr

    # j loop vectorized
    xorq    %rax, %rax            # j = 0
.L_j_vec_loop3:
    cmpq    %rcx, %rax
    jge     .L_j_scalar_loop3

    vmovupd (%r10, %rax, 8), %ymm2
    vmovupd (%r13, %rax, 8), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%r13, %rax, 8)

    addq    $4, %rax
    jmp     .L_j_vec_loop3

.L_j_scalar_loop3:
    cmpq    %rcx, %rax
    jge     .L_j_done3
    movsd   (%r10, %rax, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%r13, %rax, 8), %xmm2
    movsd   %xmm2, (%r13, %rax, 8)
    incq    %rax
    jmp     .L_j_scalar_loop3

.L_j_done3:
    incq    %rdx
    jmp     .L_k_loop3

.L_k_done3:
    # Advance row pointers
    addq    %r8, %r9              # X_row += nj8
    addq    %r11, %r13            # Z_row += nl8
    incq    %r14
    jmp     .L_i_loop3

.L_i_done3:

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
