.section .text
.global mm2
mm2:
    # Prologue: save callee-saved registers and set up frame pointer
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    vzeroupper

    # ---------------------------------------------------------
    # Register allocation (System V AMD64 ABI)
    # ---------------------------------------------------------
    # Callee-saved (preserved across the whole function):
    #   r12 = ni,   r13 = nj,   r14 = nk,   r15 = nl
    #   rbx = stride_nj8  (nj * 8)   -- used for tmp and B row stride
    #   rbp = stride_nk8  (nk * 8)   -- used for A row stride
    #   [rbp-8] = stride_nl8 (nl * 8) -- spilled to stack (C and D row stride)
    #
    # Caller-saved (free to clobber inside loops):
    #   r8  = tmp base,  r9  = A base,  r10 = B base,  r11 = C base,  rdi = D base
    #   xmm10 = alpha,   xmm11 = beta
    #   rax, rcx, rdx, rsi used as loop counters / temporaries
    # ---------------------------------------------------------

    # Save integer arguments
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl

    # Save FP arguments
    vmovsd  %xmm0, %xmm10       # alpha
    vmovsd  %xmm1, %xmm11       # beta

    # Load pointer arguments from stack (16,24,32,40,48 bytes above saved %rbp)
    movq    16(%rbp), %r8       # tmp
    movq    24(%rbp), %r9       # A
    movq    32(%rbp), %r10      # B
    movq    40(%rbp), %r11      # C
    movq    48(%rbp), %rdi      # D

    # Pre-compute constant strides
    movq    %r13, %rbx
    imulq   $8, %rbx, %rbx      # rbx = nj * 8  (stride for tmp rows and B rows)

    movq    %r14, %rbp
    imulq   $8, %rbp, %rbp      # rbp = nk * 8  (stride for A rows)

    movq    %r15, %rax
    imulq   $8, %rax, %rax
    movq    %rax, -8(%rbp)      # spill stride_nl8 = nl * 8 to stack slot

    # =========================================================
    # Phase 1: tmp = alpha * A * B     (tmp is ni x nj)
    # =========================================================
    # Loop i = 0 .. ni-1
    xorq    %rax, %rax          # i = 0
.L_loop_i1:
    cmpq    %r12, %rax
    jge     .L_end_i1

    # tmp_row_i = tmp + i * stride_nj8
    imulq   %rbx, %rax, %rsi
    addq    %r8, %rsi           # rsi = &tmp[i][0]

    # A_row_i = A + i * stride_nk8
    imulq   %rbp, %rax, %rdx
    addq    %r9, %rdx           # rdx = &A[i][0]

    # Loop j = 0 .. nj-1
    xorq    %rcx, %rcx          # j = 0
.L_loop_j1:
    cmpq    %r13, %rcx
    jge     .L_end_j1

    # Dot product: sum_k A[i][k] * B[k][j]
    vxorpd  %xmm0, %xmm0, %xmm0 # accumulator = 0
    xorq    %rsi, %rsi          # k = 0 (reuse rsi as k counter)
.L_loop_k1:
    cmpq    %r14, %rsi
    jge     .L_end_k1

    # Load A[i][k]
    vmovsd  (%rdx,%rsi,8), %xmm1

    # Load B[k][j]  at B + k*(nj*8) + j*8 = B + k*rbx + rcx*8
    # Use r12 (ni) as temporary for address calculation
    movq    %rsi, %r12
    imulq   %rbx, %r12, %r12    # r12 = k * rbx
    addq    %r10, %r12          # r12 = B + k*rbx
    vmovsd  (%r12,%rcx,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rsi
    jmp     .L_loop_k1

.L_end_k1:
    # Multiply by alpha and store to tmp[i][j]
    vmulsd  %xmm10, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rcx,8)     # rsi = tmp_row_i, rcx = j

    incq    %rcx
    jmp     .L_loop_j1

.L_end_j1:
    incq    %rax
    jmp     .L_loop_i1

.L_end_i1:

    # =========================================================
    # Phase 2: D = tmp * C + beta * D   (D is ni x nl)
    # =========================================================
    # Reload stride_nl8 from stack
    movq    -8(%rbp), %rdx      # rdx = stride_nl8 (C and D row stride)

    # Dedicate registers for Phase 2 bases:
    # r9 = tmp base, r10 = D base, r11 = C base (already)
    # r12=ni, r13=nj, r14=nk, r15=nl
    # rbx = stride_nj8, rdx = stride_nl8, rbp = stride_nk8 (unused)
    movq    %r8, %r9              # tmp base -> r9
    movq    48(%rbp), %r10        # D base -> r10

    # Loop i = 0 .. ni-1
    xorq    %rax, %rax          # i = 0
.L_loop_i2:
    cmpq    %r12, %rax
    jge     .L_end_i2

    # tmp_row_i = r9 + i*rbx
    imulq   %rbx, %rax, %rsi
    addq    %r9, %rsi           # rsi = tmp_row_i

    # D_row_i = r10 + i*rdx
    imulq   %rdx, %rax, %rdi
    addq    %r10, %rdi          # rdi = D_row_i

    # Loop l = 0 .. nl-1
    xorq    %rcx, %rcx          # l = 0
.L_loop_l2:
    cmpq    %r15, %rcx
    jge     .L_end_l2

    # Accumulator = beta * D[i][l]
    vmovsd  (%rdi,%rcx,8), %xmm0
    vmulsd  %xmm11, %xmm0, %xmm0

    # Sum over j: tmp[i][j] * C[j][l]
    xorq    %r8, %r8            # j = 0 (use r8 as j counter)
.L_loop_j2:
    cmpq    %r13, %r8
    jge     .L_end_j2

    # Load tmp[i][j] at rsi + j*8
    vmovsd  (%rsi,%r8,8), %xmm1

    # Load C[j][l] at C + j*stride_nl8 + l*8 = r11 + r8*rdx + rcx*8
    movq    %r8, %r9
    imulq   %rdx, %r9, %r9      # r9 = j * rdx
    addq    %r11, %r9           # r9 = C + j*rdx
    vmovsd  (%r9,%rcx,8), %xmm2

    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r8
    jmp     .L_loop_j2

.L_end_j2:
    vmovsd  %xmm0, (%rdi,%rcx,8)  # store D[i][l]
    incq    %rcx
    jmp     .L_loop_l2

.L_end_l2:
    incq    %rax
    jmp     .L_loop_i2

.L_end_i2:

    # =========================================================
    # Epilogue
    # =========================================================
.L_exit:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
