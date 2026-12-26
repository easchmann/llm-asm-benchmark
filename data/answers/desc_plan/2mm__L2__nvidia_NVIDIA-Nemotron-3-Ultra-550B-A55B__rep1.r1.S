.section .text
.globl mm2
.type mm2, @function
mm2:
    # ------------------------------------------------------------
    # Prologue: save callee‑saved registers
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Register assignment for loop limits and base pointers
    # ------------------------------------------------------------
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl

    # Stack arguments (after 6 pushes, original [rsp+8] is at 56(%rsp))
    movq    56(%rsp), %rbx      # B
    movq    64(%rsp), %rbp      # C
    movq    72(%rsp), %r10      # D (base, reloaded before each kernel)

    # Broadcast alpha / beta to vectors (also keep scalars in xmm2 / xmm1)
    vbroadcastsd  %xmm0, %ymm2  # ymm2 = alpha (xmm2 = alpha scalar)
    vbroadcastsd  %xmm1, %ymm3  # ymm3 = beta  (xmm1 = beta  scalar)

    # ============================================================
    # Kernel 1: tmp = alpha * A * B   (tmp is ni×nj)
    # ============================================================
    xorq    %rdi, %rdi          # i = 0
    movq    %r9, %rcx           # A_row_ptr = A
    movq    %r8, %r11           # tmp_row_ptr = tmp

.L_i_loop1:
    # ---- zero tmp[i][0..nj-1] ----
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0
    xorq    %rdx, %rdx              # j_vec = 0
    movq    %r13, %rax
    subq    $4, %rax                # rax = nj - 4
.L_zero_vec:
    cmpq    %rax, %rdx
    jg      .L_zero_scalar
    vmovupd %ymm0, (%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .L_zero_vec
.L_zero_scalar:
    cmpq    %r13, %rdx
    jge     .L_zero_done
    vmovsd  %xmm0, (%r11,%rdx,8)
    incq    %rdx
    jmp     .L_zero_scalar
.L_zero_done:

    # ---- k loop ----
    xorq    %rsi, %rsi          # k = 0
    movq    %rbx, %r10          # B_row_ptr = B
.L_k_loop:
    # load A[i][k], compute alpha*A[i][k] broadcast to ymm4
    vmovsd  (%rcx,%rsi,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4         # xmm4 *= alpha (xmm2)
    vbroadcastsd %xmm4, %ymm4           # ymm4 = alpha * A[i][k]

    # j vector loop
    xorq    %rdx, %rdx
    movq    %r13, %rax
    subq    $4, %rax
.L_j_vec_loop:
    cmpq    %rax, %rdx
    jg      .L_j_scalar_loop
    vmovupd (%r10,%rdx,8), %ymm5        # B[k][j_vec..j_vec+3]
    vmovupd (%r11,%rdx,8), %ymm1        # tmp[i][j_vec..j_vec+3]
    vfmadd231pd %ymm5, %ymm4, %ymm1     # ymm1 = ymm4*ymm5 + ymm1
    vmovupd %ymm1, (%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .L_j_vec_loop
.L_j_scalar_loop:
    cmpq    %r13, %rdx
    jge     .L_j_done
    vmovsd  (%r10,%rdx,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5         # xmm5 *= xmm4 (low 64 bits)
    vaddsd  (%r11,%rdx,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rdx,8)
    incq    %rdx
    jmp     .L_j_scalar_loop
.L_j_done:

    # advance B_row_ptr for next k
    leaq    (%r10,%r13,8), %r10         # B_row_ptr += nj*8
    incq    %rsi
    cmpq    %r14, %rsi
    jl      .L_k_loop

    # advance A_row_ptr and tmp_row_ptr for next i
    leaq    (%rcx,%r14,8), %rcx         # A_row_ptr += nk*8
    leaq    (%r11,%r13,8), %r11         # tmp_row_ptr += nj*8
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .L_i_loop1

    # ============================================================
    # Kernel 2: D = beta * D   (D is ni×nl)
    # ============================================================
    movq    72(%rsp), %rcx        # D base
    xorq    %rdi, %rdi            # i = 0
.L_i_loop2:
    xorq    %rsi, %rsi            # l_vec = 0
    movq    %r15, %rax
    subq    $4, %rax              # rax = nl - 4
.L_l_vec_loop2:
    cmpq    %rax, %rsi
    jg      .L_l_scalar_loop2
    vmovupd (%rcx,%rsi,8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rsi,8)
    addq    $4, %rsi
    jmp     .L_l_vec_loop2
.L_l_scalar_loop2:
    cmpq    %r15, %rsi
    jge     .L_l_done2
    vmovsd  (%rcx,%rsi,8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rsi,8)
    incq    %rsi
    jmp     .L_l_scalar_loop2
.L_l_done2:
    leaq    (%rcx,%r15,8), %rcx   # D_row_ptr += nl*8
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .L_i_loop2

    # ============================================================
    # Kernel 3: D += tmp * C   (D already scaled by beta)
    # ============================================================
    movq    72(%rsp), %rcx        # D base
    movq    %r8, %r11             # tmp base
    xorq    %rdi, %rdi            # i = 0
.L_i_loop3:
    xorq    %rsi, %rsi            # j = 0
    movq    %rbp, %r10            # C_row_ptr = C (reset each i)
.L_j_loop3:
    # load tmp[i][j], broadcast to ymm4
    vmovsd  (%r11,%rsi,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # l vector loop
    xorq    %rdx, %rdx
    movq    %r15, %rax
    subq    $4, %rax
.L_l_vec_loop3:
    cmpq    %rax, %rdx
    jg      .L_l_scalar_loop3
    vmovupd (%r10,%rdx,8), %ymm5        # C[j][l_vec..l_vec+3]
    vmovupd (%rcx,%rdx,8), %ymm1        # D[i][l_vec..l_vec+3]
    vfmadd231pd %ymm5, %ymm4, %ymm1     # ymm1 = ymm4*ymm5 + ymm1
    vmovupd %ymm1, (%rcx,%rdx,8)
    addq    $4, %rdx
    jmp     .L_l_vec_loop3
.L_l_scalar_loop3:
    cmpq    %r15, %rdx
    jge     .L_l_done3
    vmovsd  (%r10,%rdx,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  (%rcx,%rdx,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rdx,8)
    incq    %rdx
    jmp     .L_l_scalar_loop3
.L_l_done3:

    # advance C_row_ptr for next j
    leaq    (%r10,%r15,8), %r10         # C_row_ptr += nl*8
    incq    %rsi
    cmpq    %r13, %rsi
    jl      .L_j_loop3

    # advance D_row_ptr and tmp_row_ptr for next i
    leaq    (%rcx,%r15,8), %rcx         # D_row_ptr += nl*8
    leaq    (%r11,%r13,8), %r11         # tmp_row_ptr += nj*8
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .L_i_loop3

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

.size mm2, .-mm2
