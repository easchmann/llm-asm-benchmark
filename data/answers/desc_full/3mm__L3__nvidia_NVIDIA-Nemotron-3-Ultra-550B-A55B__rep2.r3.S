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
    # Stack layout after 6 pushes: rsp -> saved r15, r14, r13, r12, rbp, rbx
    # Original stack args at 56(%rsp)=A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G
    movq    56(%rsp), %rdi    # A
    movq    64(%rsp), %rsi    # B
    movq    72(%rsp), %rdx    # F
    movq    80(%rsp), %rcx    # C
    movq    88(%rsp), %r8     # D
    movq    96(%rsp), %r10    # G
    # r9 = E (already in register)

    # Save dimensions to callee-saved registers
    movq    %rdi, %r14        # ni (but rdi holds A, wait we need original register args)
    # We have overwritten rdi,rsi,rdx,rcx,r8 with stack args. The original register args are lost.
    # We must save register args BEFORE loading stack args.
    # Let's restart register allocation properly.

    # Actually, the register arguments are: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E.
    # We need to save them before we clobber rdi,rsi,rdx,rcx,r8.
    # So we should move them to callee-saved first.

    # Corrected order:
    # 1. Push callee-saved
    # 2. Move register args to callee-saved
    # 3. Load stack args to caller-saved
    # 4. Save all pointers to stack
    # 5. Perform matmuls

    # Since we already pushed, we need to adjust. Let's rewrite the function from scratch with correct order.

    # We'll pop the pushes we just did and restart.
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

    # Now do it correctly:

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register args: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    movq    %rdi, %r14        # ni
    movq    %rsi, %r15        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8, %rbp         # nm
    # r9 = E (keep)

    # Now load stack args (7th to 12th) into caller-saved registers
    # After 6 pushes, rsp points to saved r15. Original stack args at 56(%rsp)..=A, 64=B, 72=F, 80=C, 88=D, 96=G
    movq    56(%rsp), %rdi    # A
    movq    64(%rsp), %rsi    # B
    movq    72(%rsp), %rdx    # F
    movq    80(%rsp), %rcx    # C
    movq    88(%rsp), %r8     # D
    movq    96(%rsp), %r10    # G

    # Save all 7 pointers to stack (allocate 88 bytes for pointer save area + kernel temporaries)
    subq    $88, %rsp
    movq    %rdi, 0(%rsp)     # A
    movq    %rsi, 8(%rsp)     # B
    movq    %rdx, 16(%rsp)    # F
    movq    %rcx, 24(%rsp)    # C
    movq    %r8, 32(%rsp)     # D
    movq    %r9, 40(%rsp)     # E
    movq    %r10, 48(%rsp)    # G

    # ============================================================
    # Macro for matrix multiplication kernel
    # Inputs: rdi=M, rsi=N, rdx=K, r8=A, r9=B, r10=C
    # Uses: rbx (pushed/popped), rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # Stack: 64(%rsp)=stride_C, 72(%rsp)=stride_A, 80(%rsp)=temp A base
    # ============================================================
.macro matmul_kernel
    pushq   %rbx
    # Compute strides
    movq    %rdx, %rax
    shlq    $3, %rax
    movq    %rax, 72(%rsp)        # stride_A = K*8
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, 64(%rsp)        # stride_C = N*8

    # i loop
    xorq    %rbx, %rbx            # i = 0
.L_i_loop\@:
    cmpq    %rdi, %rbx
    jge     .L_i_done\@

    # Compute C_row = C + i * stride_C
    movq    %r10, %rax
    movq    %rbx, %rcx
    imulq   64(%rsp), %rcx
    addq    %rax, %rcx
    movq    %rcx, %r11            # r11 = C_row

    # Zero C_row
    xorq    %rcx, %rcx            # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
.L_zero_vec\@:
    leaq    4(%rcx), %rax
    cmpq    %rsi, %rax
    jg      .L_zero_scalar\@
    vmovupd %ymm0, (%r11, %rcx, 8)
    addq    $4, %rcx
    jmp     .L_zero_vec\@
.L_zero_scalar\@:
    cmpq    %rsi, %rcx
    jge     .L_zero_done\@
    movq    $0, (%r11, %rcx, 8)
    incq    %rcx
    jmp     .L_zero_scalar\@
.L_zero_done\@:

    # k loop
    xorq    %rax, %rax            # k = 0
.L_k_loop\@:
    cmpq    %rdx, %rax
    jge     .L_k_done\@

    # Load x_val = A_row[k]
    # A_row = A + i * stride_A
    movq    %r8, %rcx
    movq    %rbx, %rdx
    imulq   72(%rsp), %rdx
    addq    %rcx, %rdx            # rdx = A_row
    movsd   (%rdx, %rax, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Y_row = B + k * stride_B
    movq    %r9, %rcx
    movq    %rax, %rdx
    imulq   64(%rsp), %rdx
    addq    %rcx, %rdx            # rdx = Y_row

    # Save A base (%r8) to stack because we need %r8 for leaq in j loop
    movq    %r8, 80(%rsp)

    # j loop vectorized
    xorq    %rcx, %rcx            # j = 0
.L_j_vec_loop\@:
    leaq    4(%rcx), %r8
    cmpq    %rsi, %r8
    jg      .L_j_scalar_loop\@

    vmovupd (%rdx, %rcx, 8), %ymm2      # load Y chunk
    vmovupd (%r11, %rcx, 8), %ymm3      # load C chunk
    vfmadd231pd %ymm1, %ymm2, %ymm3     # C += x * Y
    vmovupd %ymm3, (%r11, %rcx, 8)      # store C chunk

    addq    $4, %rcx
    jmp     .L_j_vec_loop\@

.L_j_scalar_loop\@:
    cmpq    %rsi, %rcx
    jge     .L_j_done\@
    movsd   (%rdx, %rcx, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%r11, %rcx, 8), %xmm2
    movsd   %xmm2, (%r11, %rcx, 8)
    incq    %rcx
    jmp     .L_j_scalar_loop\@

.L_j_done\@:
    # Restore A base
    movq    80(%rsp), %r8
    incq    %rax
    jmp     .L_k_loop\@

.L_k_done\@:
    incq    %rbx
    jmp     .L_i_loop\@

.L_i_done\@:
    popq    %rbx
.endm

    # ============================================================
    # First multiplication: A (ni x nk) * B (nk x nj) -> E (ni x nj)
    # M = ni (r14), N = nj (r15), K = nk (r12)
    # A = 0(%rsp), B = 8(%rsp), E = 40(%rsp)
    # ============================================================
    movq    %r14, %rdi          # M
    movq    %r15, %rsi          # N
    movq    %r12, %rdx          # K
    movq    0(%rsp), %r8        # A
    movq    8(%rsp), %r9        # B
    movq    40(%rsp), %r10      # E
    matmul_kernel

    # ============================================================
    # Second multiplication: C (nj x nm) * D (nm x nl) -> F (nj x nl)
    # M = nj (r15), N = nl (r13), K = nm (rbp)
    # C = 24(%rsp), D = 32(%rsp), F = 16(%rsp)
    # ============================================================
    movq    %r15, %rdi          # M
    movq    %r13, %rsi          # N
    movq    %rbp, %rdx          # K
    movq    24(%rsp), %r8       # C
    movq    32(%rsp), %r9       # D
    movq    16(%rsp), %r10      # F
    matmul_kernel

    # ============================================================
    # Third multiplication: E (ni x nj) * F (nj x nl) -> G (ni x nl)
    # M = ni (r14), N = nl (r13), K = nj (r15)
    # E = 40(%rsp), F = 16(%rsp), G = 48(%rsp)
    # ============================================================
    movq    %r14, %rdi          # M
    movq    %r13, %rsi          # N
    movq    %r15, %rdx          # K
    movq    40(%rsp), %r8       # E
    movq    16(%rsp), %r9       # F
    movq    48(%rsp), %r10      # G
    matmul_kernel

    # Epilogue
    addq    $88, %rsp           # remove pointer save area
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm3, .-mm3
