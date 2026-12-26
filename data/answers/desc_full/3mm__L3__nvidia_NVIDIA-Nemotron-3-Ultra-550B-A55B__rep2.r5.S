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

    # Save register arguments to callee-saved registers
    movq    %rdi, %r14        # ni
    movq    %rsi, %r15        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %r13        # nl
    movq    %r8, %rbp         # nm
    # r9 = E (pointer)

    # Load stack arguments (7th to 12th) into registers
    # Stack layout after 6 pushes (48 bytes): 
    # 48(%rsp)=saved rbx, 40(%rsp)=rbp, 32(%rsp)=r12, 24(%rsp)=r13, 16(%rsp)=r14, 8(%rsp)=r15, 0(%rsp)=return addr
    # Original stack args at 56(%rsp)=A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G
    movq    56(%rsp), %rdi    # A
    movq    64(%rsp), %rsi    # B
    movq    72(%rsp), %rdx    # F
    movq    80(%rsp), %rcx    # C
    movq    88(%rsp), %r8     # D
    movq    96(%rsp), %r10    # G

    # Allocate 80 bytes for pointer save area + kernel temporaries (16-byte aligned)
    # 48 (pushes) + 80 = 128, which is 16-byte aligned
    subq    $80, %rsp
    movq    %rdi, 0(%rsp)     # A
    movq    %rsi, 8(%rsp)     # B
    movq    %rdx, 16(%rsp)    # F
    movq    %rcx, 24(%rsp)    # C
    movq    %r8, 32(%rsp)     # D
    movq    %r9, 40(%rsp)     # E
    movq    %r10, 48(%rsp)    # G

    # ============================================================
    # Macro for matrix multiplication kernel (inlined)
    # Inputs in registers:
    #   rdi = M (rows of A and C)
    #   rsi = N (cols of B and C)
    #   rdx = K (cols of A / rows of B)
    #   r8  = A (M x K)
    #   r9  = B (K x N)
    #   r10 = C (M x N, output)
    # Uses: rbx (i), rax (k), rcx (j), rdx (temp), r11 (C_row)
    # Stack temporaries: 56(%rsp)=stride_C, 64(%rsp)=stride_A, 72(%rsp)=A_base
    # ============================================================
.macro matmul_kernel
    # Compute strides
    movq    %rdx, %rax
    shlq    $3, %rax
    movq    %rax, 64(%rsp)        # stride_A = K*8
    movq    %rsi, %rax
    shlq    $3, %rax
    movq    %rax, 56(%rsp)        # stride_C = N*8 (also stride_B)

    # i loop (using rbx, callee-saved but we saved it in prologue)
    xorq    %rbx, %rbx            # i = 0
.L_i_loop\@:
    cmpq    %rdi, %rbx
    jge     .L_i_done\@

    # Compute C_row = C + i * stride_C
    movq    %r10, %rax            # C base
    movq    %rbx, %rcx
    imulq   56(%rsp), %rcx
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
    movq    %r8, %rcx             # A base
    movq    %rbx, %rdx
    imulq   64(%rsp), %rdx
    addq    %rcx, %rdx            # rdx = A_row
    movsd   (%rdx, %rax, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Y_row = B + k * stride_B (stride_B = stride_C)
    movq    %r9, %rcx             # B base
    movq    %rax, %rdx
    imulq   56(%rsp), %rdx
    addq    %rcx, %rdx            # rdx = Y_row

    # Save A base to stack (free r8 for leaq)
    movq    %r8, 72(%rsp)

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
    movq    72(%rsp), %r8
    incq    %rax
    jmp     .L_k_loop\@

.L_k_done\@:
    incq    %rbx
    jmp     .L_i_loop\@

.L_i_done\@:
.endm

    # ============================================================
    # Kernel 1: A (ni x nk) * B (nk x nj) -> E (ni x nj)
    # M = ni (r14), N = nj (r15), K = nk (r12)
    # A = 0(%rsp), B = 8(%rsp), E = 40(%rsp)
    # ============================================================
    movq    %r14, %rdi          # M
    movq    %r15, %rsi          # N
    movq    %r12, %rdx          # K
    movq    0(%rsp), %r8        # A
    movq    8(%rsp), %r9        # B
    movq    40(%rsp), %r10      # E (output)
    matmul_kernel

    # ============================================================
    # Kernel 2: C (nj x nm) * D (nm x nl) -> F (nj x nl)
    # M = nj (r15), N = nl (r13), K = nm (rbp)
    # C = 24(%rsp), D = 32(%rsp), F = 16(%rsp)
    # ============================================================
    movq    %r15, %rdi          # M
    movq    %r13, %rsi          # N
    movq    %rbp, %rdx          # K
    movq    24(%rsp), %r8       # C
    movq    32(%rsp), %r9       # D
    movq    16(%rsp), %r10      # F (output)
    matmul_kernel

    # ============================================================
    # Kernel 3: E (ni x nj) * F (nj x nl) -> G (ni x nl)
    # M = ni (r14), N = nl (r13), K = nj (r15)
    # E = 40(%rsp), F = 16(%rsp), G = 48(%rsp)
    # ============================================================
    movq    %r14, %rdi          # M
    movq    %r13, %rsi          # N
    movq    %r15, %rdx          # K
    movq    40(%rsp), %r8       # E
    movq    16(%rsp), %r9       # F
    movq    48(%rsp), %r10      # G (output)
    matmul_kernel

    # Epilogue
    addq    $80, %rsp           # remove pointer save area
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
