# x86-64 assembly for mm3: G = (A*B) * (C*D)
# Uses AVX2 (256-bit) for double precision.
# System V AMD64 calling convention.
# No external calls, all sizes runtime.

.section .text
.globl mm3
.type mm3, @function
mm3:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $104, %rsp            # 13 slots: 11 params + 2 scratch

    # Store parameters in stack frame (relative to %rbp)
    movq    %rdi, -48(%rbp)       # ni
    movq    %rsi, -56(%rbp)       # nj
    movq    %rdx, -64(%rbp)       # nk
    movq    %rcx, -72(%rbp)       # nl
    movq    %r8,  -80(%rbp)       # nm
    movq    %r9,  -88(%rbp)       # E
    movq    16(%rbp), %rax
    movq    %rax, -96(%rbp)       # A
    movq    24(%rbp), %rax
    movq    %rax, -104(%rbp)      # B
    movq    32(%rbp), %rax
    movq    %rax, -112(%rbp)      # F
    movq    40(%rbp), %rax
    movq    %rax, -120(%rbp)      # C
    movq    48(%rbp), %rax
    movq    %rax, -128(%rbp)      # D
    movq    56(%rbp), %rax
    movq    %rax, -136(%rbp)      # G

    # Load dimensions into callee-saved registers
    movq    -48(%rbp), %r12       # ni
    movq    -56(%rbp), %r13       # nj
    movq    -64(%rbp), %r14       # nk
    movq    -72(%rbp), %r15       # nl
    movq    -80(%rbp), %rbx       # nm

    # Precompute strides (in registers, reused across multiplications)
    # stride_A = nk*8, stride_E = nj*8, stride_C = nm*8, stride_F = nl*8
    movq    %r14, %r8
    shlq    $3, %r8               # stride_A (nk*8)
    movq    %r13, %r9
    shlq    $3, %r9               # stride_E (nj*8)
    movq    %rbx, %r10
    shlq    $3, %r10              # stride_C (nm*8)
    movq    %r15, %r11
    shlq    $3, %r11              # stride_F (nl*8)

    # =========================================================
    # 1) E = A * B   (ni x nj) = (ni x nk) * (nk x nj)
    # =========================================================
    # Zero E
    movq    %r12, %rax            # ni
    movq    -88(%rbp), %rdi       # E base
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %rax, %rax
    jz      .after_zero_E
.zero_E_outer:
    movq    %r13, %rcx            # nj
    xorq    %rsi, %rsi            # col index
.zero_E_inner_vec:
    cmpq    $4, %rcx
    jb      .zero_E_inner_scalar
    vmovupd %ymm0, (%rdi,%rsi,8)
    addq    $4, %rsi
    subq    $4, %rcx
    jmp     .zero_E_inner_vec
.zero_E_inner_scalar:
    testq   %rcx, %rcx
    jz      .zero_E_row_done
    movq    $0, (%rdi,%rsi,8)
    incq    %rsi
    decq    %rcx
    jmp     .zero_E_inner_scalar
.zero_E_row_done:
    addq    %r9, %rdi             # advance by stride_E
    decq    %rax
    jnz     .zero_E_outer
.after_zero_E:

    # Multiply A * B -> E
    # Registers:
    # %r12 = ni, %r13 = nj, %r14 = nk
    # %r8  = stride_A, %r9 = stride_E
    # %rdi = B_row (initially B base)
    # %rsi = A_elem_ptr
    # %r10 = E_row (we'll use %r10 for E_row)
    # %r11 = free (stride_F, not used here)
    # %rbx = nm (not used)
    # %r15 = nl (not used)
    # %rax = k, %rcx = i, %rdx = j
    # %rbp = vector count (scratch)
    movq    -104(%rbp), %rdi      # B base -> B_row
    xorq    %rax, %rax            # k = 0
.loop_k1:
    cmpq    %r14, %rax
    jge     .end_loop_k1

    # base_A = A + k*8
    movq    -96(%rbp), %rsi       # A base
    leaq    (%rsi,%rax,8), %rsi   # A_elem_ptr = base_A

    movq    -88(%rbp), %r10       # E_row = E base

    xorq    %rcx, %rcx            # i = 0
.loop_i1:
    cmpq    %r12, %rcx
    jge     .end_loop_i1

    vmovsd  (%rsi), %xmm1         # load x_ik
    vbroadcastsd %xmm1, %ymm1

    # Vectorized inner loop over j (4 doubles per iteration)
    movq    %r13, %rbp            # nj
    shrq    $2, %rbp              # vector_count = nj/4
    xorq    %rdx, %rdx            # j = 0
    testq   %rbp, %rbp
    jz      .scalar_loop_j1
.vec_loop_j1:
    vmovupd (%r10,%rdx,8), %ymm2
    vmovupd (%rdi,%rdx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rdx,8)
    addq    $4, %rdx
    decq    %rbp
    jnz     .vec_loop_j1

.scalar_loop_j1:
    # Remainder: nj % 4
    movq    %r13, %rbp
    andq    $3, %rbp
    testq   %rbp, %rbp
    jz      .end_loop_j1
.scalar_body_j1:
    vmovsd  (%r10,%rdx,8), %xmm2
    vmovsd  (%rdi,%rdx,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rdx,8)
    incq    %rdx
    decq    %rbp
    jnz     .scalar_body_j1

.end_loop_j1:
    addq    %r8, %rsi             # A_elem_ptr += stride_A
    addq    %r9, %r10             # E_row += stride_E
    incq    %rcx
    jmp     .loop_i1

.end_loop_i1:
    addq    %r9, %rdi             # B_row += stride_E (since B row stride = nj*8)
    incq    %rax
    jmp     .loop_k1

.end_loop_k1:

    # =========================================================
    # 2) F = C * D   (nj x nl) = (nj x nm) * (nm x nl)
    # =========================================================
    # Zero F
    movq    %r13, %rax            # nj
    movq    -112(%rbp), %rdi      # F base
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %rax, %rax
    jz      .after_zero_F
.zero_F_outer:
    movq    %r15, %rcx            # nl
    xorq    %rsi, %rsi
.zero_F_inner_vec:
    cmpq    $4, %rcx
    jb      .zero_F_inner_scalar
    vmovupd %ymm0, (%rdi,%rsi,8)
    addq    $4, %rsi
    subq    $4, %rcx
    jmp     .zero_F_inner_vec
.zero_F_inner_scalar:
    testq   %rcx, %rcx
    jz      .zero_F_row_done
    movq    $0, (%rdi,%rsi,8)
    incq    %rsi
    decq    %rcx
    jmp     .zero_F_inner_scalar
.zero_F_row_done:
    addq    %r11, %rdi            # stride_F = nl*8
    decq    %rax
    jnz     .zero_F_outer
.after_zero_F:

    # Multiply C * D -> F
    # Registers:
    # %r13 = nj, %rbx = nm, %r15 = nl
    # %r10 = stride_C, %r11 = stride_F
    # %rdi = D_row (initially D base)
    # %rsi = C_elem_ptr
    # %r8  = F_row (free, was stride_A)
    # %r9  = free (stride_E)
    # %rax = m, %rcx = j, %rdx = l
    # %rbp = vector count
    movq    -128(%rbp), %rdi      # D base -> D_row
    xorq    %rax, %rax            # m = 0
.loop_m2:
    cmpq    %rbx, %rax
    jge     .end_loop_m2

    movq    -120(%rbp), %rsi      # C base
    leaq    (%rsi,%rax,8), %rsi   # C_elem_ptr = C + m*8

    movq    -112(%rbp), %r8       # F_row = F base

    xorq    %rcx, %rcx            # j = 0
.loop_j2:
    cmpq    %r13, %rcx
    jge     .end_loop_j2

    vmovsd  (%rsi), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized over l
    movq    %r15, %rbp            # nl
    shrq    $2, %rbp
    xorq    %rdx, %rdx
    testq   %rbp, %rbp
    jz      .scalar_loop_l2
.vec_loop_l2:
    vmovupd (%r8,%rdx,8), %ymm2
    vmovupd (%rdi,%rdx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rdx,8)
    addq    $4, %rdx
    decq    %rbp
    jnz     .vec_loop_l2

.scalar_loop_l2:
    movq    %r15, %rbp
    andq    $3, %rbp
    testq   %rbp, %rbp
    jz      .end_loop_l2
.scalar_body_l2:
    vmovsd  (%r8,%rdx,8), %xmm2
    vmovsd  (%rdi,%rdx,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rdx,8)
    incq    %rdx
    decq    %rbp
    jnz     .scalar_body_l2

.end_loop_l2:
    addq    %r10, %rsi            # C_elem_ptr += stride_C
    addq    %r11, %r8             # F_row += stride_F
    incq    %rcx
    jmp     .loop_j2

.end_loop_j2:
    addq    %r11, %rdi            # D_row += stride_F
    incq    %rax
    jmp     .loop_m2

.end_loop_m2:

    # =========================================================
    # 3) G = E * F   (ni x nl) = (ni x nj) * (nj x nl)
    # =========================================================
    # Zero G
    movq    %r12, %rax            # ni
    movq    -136(%rbp), %rdi      # G base
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %rax, %rax
    jz      .after_zero_G
.zero_G_outer:
    movq    %r15, %rcx            # nl
    xorq    %rsi, %rsi
.zero_G_inner_vec:
    cmpq    $4, %rcx
    jb      .zero_G_inner_scalar
    vmovupd %ymm0, (%rdi,%rsi,8)
    addq    $4, %rsi
    subq    $4, %rcx
    jmp     .zero_G_inner_vec
.zero_G_inner_scalar:
    testq   %rcx, %rcx
    jz      .zero_G_row_done
    movq    $0, (%rdi,%rsi,8)
    incq    %rsi
    decq    %rcx
    jmp     .zero_G_inner_scalar
.zero_G_row_done:
    addq    %r11, %rdi            # stride_G = nl*8 (same as stride_F)
    decq    %rax
    jnz     .zero_G_outer
.after_zero_G:

    # Multiply E * F -> G
    # Registers:
    # %r12 = ni, %r13 = nj, %r15 = nl
    # %r9  = stride_E (nj*8), %r11 = stride_F (nl*8)
    # %rdi = F_row (initially F base)
    # %rsi = E_elem_ptr
    # %r8  = G_row
    # %r10 = free
    # %rax = j, %rcx = i, %rdx = l
    # %rbp = vector count
    movq    -112(%rbp), %rdi      # F base -> F_row
    xorq    %rax, %rax            # j = 0
.loop_j3:
    cmpq    %r13, %rax
    jge     .end_loop_j3

    movq    -88(%rbp), %rsi       # E base
    leaq    (%rsi,%rax,8), %rsi   # E_elem_ptr = E + j*8

    movq    -136(%rbp), %r8       # G_row = G base

    xorq    %rcx, %rcx            # i = 0
.loop_i3:
    cmpq    %r12, %rcx
    jge     .end_loop_i3

    vmovsd  (%rsi), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vectorized over l
    movq    %r15, %rbp            # nl
    shrq    $2, %rbp
    xorq    %rdx, %rdx
    testq   %rbp, %rbp
    jz      .scalar_loop_l3
.vec_loop_l3:
    vmovupd (%r8,%rdx,8), %ymm2
    vmovupd (%rdi,%rdx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rdx,8)
    addq    $4, %rdx
    decq    %rbp
    jnz     .vec_loop_l3

.scalar_loop_l3:
    movq    %r15, %rbp
    andq    $3, %rbp
    testq   %rbp, %rbp
    jz      .end_loop_l3
.scalar_body_l3:
    vmovsd  (%r8,%rdx,8), %xmm2
    vmovsd  (%rdi,%rdx,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rdx,8)
    incq    %rdx
    decq    %rbp
    jnz     .scalar_body_l3

.end_loop_l3:
    addq    %r9, %rsi             # E_elem_ptr += stride_E
    addq    %r11, %r8             # G_row += stride_F
    incq    %rcx
    jmp     .loop_i3

.end_loop_i3:
    addq    %r11, %rdi            # F_row += stride_F
    incq    %rax
    jmp     .loop_j3

.end_loop_j3:

    # Epilogue
    addq    $104, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
