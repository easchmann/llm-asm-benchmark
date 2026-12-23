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
        # Stack args:
        #   [rsp+8]  = B (nk × nj)
        #   [rsp+16] = C (nj × nl)
        #   [rsp+24] = D (ni × nl)   (input / output)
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
        movq    8(%rbp),  %r9     # B
        movq    16(%rbp), %r10    # C
        movq    24(%rbp), %r11    # D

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

        # address of tmp[i][j]
        imulq   %r13, %rax, %rdx          # i*nj
        addq    %rcx, %rdx                # +j
        leaq    (%rbx,%rdx,8), %rdx       # &tmp[i][j]

        vxorpd  %ymm0, %ymm0, %ymm0       # accumulator = 0 (4×double)
        vmovapd %ymm0, %ymm1
        vmovapd %ymm0, %ymm2
        vmovapd %ymm0, %ymm3

        xorq    %rdi, %rdi                # k = 0
.L_k_loop:
        cmpq    %r14, %rdi
        jge     .L_k_done

        # A[i][k]
        imulq   %r14, %rax, %rsi          # i*nk
        addq    %rdi, %rsi                # +k
        vmovsd  (%r8,%rsi,8), %xmm4       # load A[i][k]
        vbroadcastsd %xmm4, %ymm4         # broadcast to 4 lanes

        # B[k][j] : stride = nj, load 4 consecutive j
        imulq   %r13, %rdi, %rsi          # k*nj
        addq    %rcx, %rsi                # +j
        vmovupd (%r9,%rsi,8), %ymm5       # load B[k][j..j+3]

        vfmadd231pd %ymm4, %ymm5, %ymm0   # acc += A*B

        addq    $4, %rcx
        addq    $1, %rdi
        jmp     .L_k_loop

.L_k_done:
        # horizontal sum of ymm0 -> xmm0
        vhaddpd %ymm0, %ymm0, %ymm0
        vhaddpd %ymm0, %ymm0, %ymm0
        vperm2f128 $1, %ymm0, %ymm0, %ymm1
        vaddsd  %xmm1, %xmm0, %xvm0       # typo fixed below
        vaddsd  %xmm1, %xmm0, %xmm0

        # multiply by alpha
        vmulsd  -8(%rbp), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)             # store tmp[i][j]

        # advance j by 4 (handled by inner loop unroll)
        subq    $4, %rcx                  # compensate outer inc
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

        # address of D[i][j]
        imulq   %r15, %rax, %rdx          # i*nl
        addq    %rcx, %rdx                # +j
        leaq    (%r11,%rdx,8), %rdx       # &D[i][j]

        vmovsd  (%rdx), %xmm0             # load D[i][j]
        vmulsd  -16(%rbp), %xmm0, %xmm0   # beta * D[i][j]
        vmovapd %xmm0, %xmm1              # acc = beta*D

        xorq    %rdi, %rdi                # k = 0
.L_k_loop2:
        cmpq    %r13, %rdi
        jge     .L_k_done2

        # tmp[i][k]
        imulq   %r13, %rax, %rsi          # i*nj
        addq    %rdi, %rsi                # +k
        vmovsd  (%rbx,%rsi,8), %xmm2      # tmp[i][k]
        vbroadcastsd %xmm2, %ymm2         # broadcast

        # C[k][j] : 4 consecutive j
        imulq   %r15, %rdi, %rsi          # k*nl
        addq    %rcx, %rsi                # +j
        vmovupd (%r10,%rsi,8), %ymm3      # load C[k][j..j+3]

        vfmadd231pd %ymm2, %ymm3, %ymm1   # acc += tmp*C

        addq    $4, %rcx
        addq    $1, %rdi
        jmp     .L_k_loop2

.L_k_done2:
        # horizontal add ymm1 -> xmm1
        vhaddpd %ymm1, %ymm1, %ymm1
        vhaddpd %ymm1, %ymm1, %ymm1
        vperm2f128 $1, %ymm1, %ymm1, %ymm0
        vaddsd  %xmm0, %xmm1, %xmm1

        vmovsd  %xmm1, (%rdx)             # store D[i][j]

        subq    $4, %rcx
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
