# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI
# SSE2 / AVX / AVX2 (no AVX-512)

.section .text
.globl  mm2
.type   mm2,@function
mm2:
    # ------------------------------------------------------------
    # Argument registers (System V AMD64):
    #   rdi  = ni
    #   rsi  = nj
    #   rdx  = nk
    #   rcx  = nl
    #   xmm0 = alpha
    #   xmm1 = beta
    #   r8   = tmp   (ni × nj)
    #   r9   = A     (ni × nk)
    # Stack args (after push %rbp, %rsp+16 points to old %rbp):
    #   16(%rbp) = B (nk × nj)
    #   24(%rbp) = C (nj × nl)
    #   32(%rbp) = D (ni × nl)   (input / output)
    # ------------------------------------------------------------

    # ---------- prologue ----------
    pushq   %rbp
    movq    %rsp, %rbp

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ---------- save arguments ----------
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl
    movq    %r8,  %rbx        # tmp
    movq    %r9,  %r8         # A
    movq    16(%rbp), %r9     # B
    movq    24(%rbp), %r10    # C
    movq    32(%rbp), %r11    # D

    vmovsd  %xmm0, -8(%rbp)   # alpha (spill)
    vmovsd  %xmm1, -16(%rbp)  # beta  (spill)

    # ============================================================
    # PHASE 1 :  tmp[i][j] = alpha * Σ_k A[i][k] * B[k][j]
    # ============================================================
    xorq    %rax, %rax                # i = 0
.L_outer_i:
    cmpq    %r12, %rax
    jge     .L_phase1_done

    xorq    %rcx, %rcx                # j = 0
.L_outer_j:
    cmpq    %r13, %rcx
    jge     .L_next_i

    # Process j in chunks of 4 (vector width)
    movq    %rcx, %rdi                # save j

    # address of tmp[i][j]
    imulq   %r13, %rax, %rdx          # i*nj
    addq    %rdi, %rdx                # +j
    leaq    (%rbx,%rdx,8), %rdx       # &tmp[i][j]

    vxorpd  %ymm0, %ymm0, %ymm0       # accumulator = 0 (4×double)
    vmovapd %ymm0, %ymm1
    vmovapd %ymm0, %ymm2
    vmovapd %ymm0, %ymm3

    xorq    %rsi, %rsi                # k = 0
.L_k_loop:
    cmpq    %r14, %rsi
    jge     .L_k_done

    # A[i][k]
    imulq   %r14, %rax, %rcx          # i*nk
    addq    %rsi, %rcx                # +k
    vmovsd  (%r8,%rcx,8), %xmm4       # load A[i][k]
    vbroadcastsd %xmm4, %ymm4         # broadcast to 4 lanes

    # B[k][j] : stride = nj, load 4 consecutive j
    imulq   %r13, %rsi, %rcx          # k*nj
    addq    %rdi, %rcx                # +j
    vmovupd (%r9,%rcx,8), %ymm5       # load B[k][j..j+3]

    vfmadd231pd %ymm4, %ymm5, %ymm0   # acc0 += A*B

    addq    $1, %rsi
    jmp     .L_k_loop

.L_k_done:
    # horizontal sum of ymm0 -> xmm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # multiply by alpha
    vmulsd  -8(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)             # store tmp[i][j]

    # advance j by 1
    addq    $1, %rdi
    movq    %rdi, %rcx
    jmp     .L_outer_j

.L_next_i:
    addq    $1, %rax
    jmp     .L_outer_i

.L_phase1_done:

    # ============================================================
    # PHASE 2 :  D[i][j] = beta*D[i][j] + Σ_k tmp[i][k] * C[k][j]
    # ============================================================
    xorq    %rax, %rax                # i = 0
.L_outer_i2:
    cmpq    %r12, %rax
    jge     .L_all_done

    xorq    %rcx, %rcx                # j = 0
.L_outer_j2:
    cmpq    %r15, %rcx
    jge     .L_next_i2

    # Process j in chunks of 4
    movq    %rcx, %rdi                # save j

    # address of D[i][j]
    imulq   %r15, %rax, %rdx          # i*nl
    addq    %rdi, %rdx                # +j
    leaq    (%r11,%rdx,8), %rdx       # &D[i][j]

    vmovsd  (%rdx), %xmm0             # load D[i][j]
    vmulsd  -16(%rbp), %xmm0, %xmm0   # beta * D[i][j]
    vmovapd %xmm0, %xmm1              # acc = beta*D

    xorq    %rsi, %rsi                # k = 0
.L_k_loop2:
    cmpq    %r13, %rsi
    jge     .L_k_done2

    # tmp[i][k]
    imulq   %r13, %rax, %rcx          # i*nj
    addq    %rsi, %rcx                # +k
    vmovsd  (%rbx,%rcx,8), %xmm2      # tmp[i][k]
    vbroadcastsd %xmm2, %ymm2         # broadcast

    # C[k][j] : 4 consecutive j
    imulq   %r15, %rsi, %rcx          # k*nl
    addq    %rdi, %rcx                # +j
    vmovupd (%r10,%rcx,8), %ymm3      # load C[k][j..j+3]

    vfmadd231pd %ymm2, %ymm3, %ymm1   # acc += tmp*C

    addq    $1, %rsi
    jmp     .L_k_loop2

.L_k_done2:
    # horizontal add ymm1 -> xmm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vperm2f128 $1, %ymm1, %ymm1, %ymm0
    vaddsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%rdx)             # store D[i][j]

    # advance j by 1
    addq    $1, %rdi
    movq    %rdi, %rcx
    jmp     .L_outer_j2

.L_next_i2:
    addq    $1, %rax
    jmp     .L_outer_i2

.L_all_done:
    # ---------- epilogue ----------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
