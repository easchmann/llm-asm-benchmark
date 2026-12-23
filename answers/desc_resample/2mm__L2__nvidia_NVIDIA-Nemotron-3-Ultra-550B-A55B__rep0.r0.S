.globl mm2
.type mm2, @function
mm2:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment after prologue (rsp aligned by 48 bytes):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8  = tmp, r9 = A
    # Stack arguments: B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
    movq    56(%rsp), %r10      # B
    movq    64(%rsp), %r11      # C
    movq    72(%rsp), %r12      # D

    # Move sizes to callee-saved registers for safekeeping
    movq    %rdi, %r13          # ni
    movq    %rsi, %r14          # nj
    movq    %rdx, %r15          # nk
    movq    %rcx, %rbx          # nl

    # ------------------------------------------------------------
    # Step 1: Zero tmp matrix (ni x nj)
    # ------------------------------------------------------------
    movq    %r8, %rbp           # tmp_row = tmp base
    movq    %r13, %rdi          # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # zero vector
.Lzero_rows:
    movq    %r14, %rsi          # remaining columns = nj
    xorq    %rax, %rax          # column index
.Lzero_cols_vec:
    cmpq    $4, %rsi
    jl      .Lzero_cols_scalar
    vmovupd %ymm0, (%rbp,%rax,8)
    addq    $4, %rax
    subq    $4, %rsi
    jmp     .Lzero_cols_vec
.Lzero_cols_scalar:
    testq   %rsi, %rsi
    jz      .Lzero_next_row
    movq    $0, (%rbp,%rax,8)
    incq    %rax
    decq    %rsi
    jmp     .Lzero_cols_scalar
.Lzero_next_row:
    leaq    (,%r14,8), %rax     # tmp_stride = nj * 8
    addq    %rax, %rbp          # advance to next row
    incq    %rdi
    cmpq    %r13, %rdi
    jl      .Lzero_rows

    # ------------------------------------------------------------
    # Step 2: Compute tmp = alpha * A * B
    # ------------------------------------------------------------
    movq    %r9, %rax           # A_row = A base
    movq    %r8, %rbp           # tmp_row = tmp base
    xorq    %rdi, %rdi          # i = 0
.Lloop_i:
    movq    %r10, %rcx          # B_row = B base
    xorq    %rsi, %rsi          # k = 0
.Lloop_k:
    # Load A[i][k], multiply by alpha, broadcast to ymm1
    vmovsd  (%rax,%rsi,8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4     # xmm4 = alpha * A_ik
    vbroadcastsd %xmm4, %ymm1       # ymm1 = broadcast(alpha * A_ik)

    xorq    %rdx, %rdx          # j = 0
.Lloop_j_vec:
    movq    %r14, %r9           # r9 = nj
    subq    %rdx, %r9           # remaining = nj - j
    cmpq    $4, %r9
    jl      .Lloop_j_scalar

    vmovupd (%rcx,%rdx,8), %ymm2      # B[k][j:j+3]
    vmovupd (%rbp,%rdx,8), %ymm3      # tmp[i][j:j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm3   # tmp += alpha*A_ik * B
    vmovupd %ymm3, (%rbp,%rdx,8)      # store
    addq    $4, %rdx
    jmp     .Lloop_j_vec
.Lloop_j_scalar:
    testq   %r9, %r9
    jz      .Lloop_k_next
    vmovsd  (%rcx,%rdx,8), %xmm2
    vmovsd  (%rbp,%rdx,8), %xmm3
    vfmadd231sd %xmm4, %xmm2, %xmm3   # scalar fmadd
    vmovsd  %xmm3, (%rbp,%rdx,8)
    incq    %rdx
    decq    %r9
    jnz     .Lloop_j_scalar
.Lloop_k_next:
    incq    %rsi
    leaq    (,%r14,8), %r9            # B_stride = nj * 8
    addq    %r9, %rcx                 # advance B_row
    cmpq    %r15, %rsi
    jl      .Lloop_k

    # Advance to next i
    incq    %rdi
    leaq    (,%r15,8), %r9            # A_stride = nk * 8
    addq    %r9, %rax                 # advance A_row
    leaq    (,%r14,8), %r9            # tmp_stride = nj * 8
    addq    %r9, %rbp                 # advance tmp_row
    cmpq    %r13, %rdi
    jl      .Lloop_i

    # ------------------------------------------------------------
    # Step 3: Scale D by beta (D = beta * D)
    # ------------------------------------------------------------
    vbroadcastsd %xmm1, %ymm4         # ymm4 = broadcast(beta)
    movq    %r12, %rax                # D_row = D base
    xorq    %rdi, %rdi                # i = 0
.Lscale_i_loop:
    xorq    %rdx, %rdx                # l = 0
.Lscale_l_vec:
    movq    %rbx, %r9                 # r9 = nl
    subq    %rdx, %r9                 # remaining = nl - l
    cmpq    $4, %r9
    jl      .Lscale_l_scalar
    vmovupd (%rax,%rdx,8), %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rax,%rdx,8)
    addq    $4, %rdx
    jmp     .Lscale_l_vec
.Lscale_l_scalar:
    testq   %r9, %r9
    jz      .Lscale_next_row
    vmovsd  (%rax,%rdx,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rax,%rdx,8)
    incq    %rdx
    decq    %r9
    jnz     .Lscale_l_scalar
.Lscale_next_row:
    leaq    (,%rbx,8), %r9            # D_stride = nl * 8
    addq    %r9, %rax                 # advance D_row
    incq    %rdi
    cmpq    %r13, %rdi
    jl      .Lscale_i_loop

    # ------------------------------------------------------------
    # Step 4: D += tmp * C
    # ------------------------------------------------------------
    movq    %r8, %rbp                 # tmp_row = tmp base
    movq    %r12, %rax                # D_row = D base
    xorq    %rdi, %rdi                # i = 0
.Lloop_i2:
    movq    %r11, %r10                # C_row = C base (will be advanced per k)
    xorq    %rsi, %rsi                # k = 0
.Lloop_k2:
    vmovsd  (%rbp,%rsi,8), %xmm4      # tmp[i][k]
    vbroadcastsd %xmm4, %ymm1         # ymm1 = broadcast(tmp_ik)

    xorq    %rdx, %rdx                # l = 0
.Lloop_l_vec:
    movq    %rbx, %r9                 # r9 = nl
    subq    %rdx, %r9                 # remaining = nl - l
    cmpq    $4, %r9
    jl      .Lloop_l_scalar
    vmovupd (%r10,%rdx,8), %ymm2      # C[k][l:l+3]
    vmovupd (%rax,%rdx,8), %ymm3      # D[i][l:l+3]
    vfmadd231pd %ymm1, %ymm2, %ymm3   # D += tmp_ik * C
    vmovupd %ymm3, (%rax,%rdx,8)
    addq    $4, %rdx
    jmp     .Lloop_l_vec
.Lloop_l_scalar:
    testq   %r9, %r9
    jz      .Lloop_k_next2
    vmovsd  (%r10,%rdx,8), %xmm2
    vmovsd  (%rax,%rdx,8), %xmm3
    vfmadd231sd %xmm4, %xmm2, %xmm3   # scalar fmadd
    vmovsd  %xmm3, (%rax,%rdx,8)
    incq    %rdx
    decq    %r9
    jnz     .Lloop_l_scalar
.Lloop_k_next2:
    incq    %rsi
    leaq    (,%rbx,8), %r9            # C_stride = nl * 8
    addq    %r9, %r10                 # advance C_row
    cmpq    %r14, %rsi
    jl      .Lloop_k2

    # Advance to next i
    leaq    (,%r14,8), %r9            # tmp_stride = nj * 8
    addq    %r9, %rbp                 # advance tmp_row
    leaq    (,%rbx,8), %r9            # D_stride = nl * 8
    addq    %r9, %rax                 # advance D_row
    incq    %rdi
    cmpq    %r13, %rdi
    jl      .Lloop_i2

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
