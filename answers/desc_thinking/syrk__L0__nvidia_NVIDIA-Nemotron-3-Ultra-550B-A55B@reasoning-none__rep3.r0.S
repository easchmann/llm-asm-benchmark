.text
.p2align 4,,15
.globl syrk
.type   syrk, @function
syrk:
    # ============================================================
    # Register mapping (System V AMD64 ABI)
    # ============================================================
    # rdi = n, rsi = m, rdx = alpha, rcx = beta
    # r8  = C (output), r9  = A (input)
    # ============================================================
    # ymm0 = alpha (broadcast)
    # ymm1 = beta  (broadcast)
    # ============================================================

    # ------------------------------------------------------------
    # Prologue: save callee-saved registers we will use
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Move scalar args to temporaries, broadcast to vectors
    # ------------------------------------------------------------
    movq    %rdi, %r11          # r11 = n
    movq    %rsi, %r10          # r10 = m
    movq    %r8,  %r12          # r12 = C
    movq    %r9,  %r13          # r13 = A

    vmovsd  %xmm0, %xmm0        # alpha already in xmm0
    vmovsd  %xmm1, %xmm1        # beta  already in xmm1
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha broadcast
    vbroadcastsd %xmm1, %ymm1   # ymm1 = beta  broadcast

    # ------------------------------------------------------------
    # Constants
    # ------------------------------------------------------------
    movq    $8, %rax            # element size
    imulq   %r11, %rax          # rax = n * 8  (row stride of C in bytes)

    # ------------------------------------------------------------
    # Outer loop over i (0 .. n-1)
    # ------------------------------------------------------------
    xorq    %r14, %r14          # r14 = i
.L_outer_i:
    cmpq    %r11, %r14
    jge     .L_outer_end

    # ---- Scale lower triangle of row i (columns 0..i) by beta ----
    leaq    (%r12,%r14,8), %rdi     # rdi = &C[i][0]
    leaq    (%rdi,%r14,8), %rsi     # rsi = &C[i][i] (end+8)
    vxorpd  %ymm2, %ymm2, %ymm2     # clear ymm2 (unused)
.L_scale_row:
    cmpq    %rsi, %rdi
    jge     .L_scale_done
    # Process 4 doubles at a time where possible
    leaq    32(%rdi), %rdx
    cmpq    %rsi, %rdx
    jg      .L_scale_scalar
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq    $32, %rdi
    jmp     .L_scale_row
.L_scale_scalar:
    cmpq    %rsi, %rdi
    jge     .L_scale_done
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rdi
    jmp     .L_scale_scalar
.L_scale_done:

    # ---- Rank-k update: C[i, 0..i] += alpha * A[i,:] * A[0..i,:]^T ----
    # r15 = k loop index
    xorq    %r15, %r15
.L_k_loop:
    cmpq    %r10, %r15
    jge     .L_k_done

    # Load A[i,k] broadcast
    movq    %r13, %rax
    leaq    (%rax,%r14,8), %rax        # &A[i][0]
    leaq    (%rax,%r15,8), %rax        # &A[i][k]
    vmovsd  (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2          # ymm2 = A[i,k]

    # Inner loop over j = 0..i, step 4
    xorq    %rbp, %rbp                 # rbp = j
.L_j_loop:
    cmpq    %r14, %rbp
    jg      .L_j_done

    # Address of C[i][j]
    leaq    (%r12,%r14,8), %rax        # &C[i][0]
    leaq    (%rax,%rbp,8), %rax        # &C[i][j]
    # Address of A[j][k]
    leaq    (%r13,%rbp,8), %rbx        # &A[j][0]
    leaq    (%rbx,%r15,8), %rbx        # &A[j][k]

    # Check if we have 4 elements remaining (j+3 <= i)
    leaq    3(%rbp), %rdx
    cmpq    %r14, %rdx
    jg      .L_j_scalar

    # Vector path: 4 doubles
    vmovupd (%rbx), %ymm3              # load A[j:j+3, k]
    vmulpd  %ymm2, %ymm3, %ymm3        # * A[i,k]
    vmulpd  %ymm0, %ymm3, %ymm3        # * alpha
    vaddpd  (%rax), %ymm3, %ymm3       # + C[i, j:j+3]
    vmovupd %ymm3, (%rax)              # store
    addq    $4, %rbp
    jmp     .L_j_loop

.L_j_scalar:
    # Scalar cleanup for last 1..3 elements
    cmpq    %r14, %rbp
    jg      .L_j_done
    vmovsd  (%rbx), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  (%rax), %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)
    addq    $1, %rbp
    jmp     .L_j_scalar

.L_j_done:
    incq    %r15
    jmp     .L_k_loop

.L_k_done:
    incq    %r14
    jmp     .L_outer_i

.L_outer_end:
    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size   syrk, .-syrk
