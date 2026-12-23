    .globl bicg
    .text
    .p2align 4

bicg:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # keep 16-byte alignment (was 48, now 56)

    # Arguments (System V x86-64):
    # %rdi: m, %rsi: n, %rdx: A, %rcx: s, %r8: q, %r9: p, +16(%rsp): r
    # After 6 pushes + subq $8:
    #   rsp points to 56 bytes below original
    #   original rsp + 16 (arg r) is at [rsp + 56 + 16] = [rsp + 72]?
    #   Wait: 6 pushes = 48 bytes. subq $8 = 56 bytes total.
    #   Original arg r was at [orig_rsp + 16].
    #   New rsp = orig_rsp - 56.
    #   So r is at [rsp + 56 + 16] = [rsp + 72].

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = s
    movq    %r8,  %rbx          # rbx = q
    movq    %r9,  %rbp          # rbp = p
    movq    72(%rsp), %r11      # r11 = r

    # Precompute row stride in bytes
    imulq   $8, %r12, %r10      # r10 = m * 8

    # =====================================================================
    # Loop 1: Compute s = A^T * r
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    # =====================================================================

    movq    $0, %rcx            # rcx = jb (current column block start)
    cmpq    %r12, %rcx
    jge     .L1_done            # if jb >= m, done

.L1_outer:
    # Check if we have a full vector block (8 elements)
    leaq    8(%rcx), %rax
    cmpq    %r12, %rax
    je      .L1_vec_block

.L1_scalar_block:
    # Scalar path: Process remaining (m - jb) columns
    movq    %r12, %rax
    subq    %rcx, %rax          # rax = rem (1 to 7)
    movq    $0, %rdi            # k = 0

.L1_scalar_k_loop:
    cmpq    %rax, %rdi
    jge     .L1_scalar_done

    # Current column index: col = rcx + rdi
    leaq    (%rcx, %rdi, 1), %rsi  # rsi = col
    imulq   $8, %rsi, %rsi      # rsi = col * 8 (byte offset)

    vxorpd  %xmm0, %xmm0, %xmm0 # acc = 0.0

    movq    $0, %rdx            # i = 0
.L1_scalar_i_loop:
    # r[i]
    vmovsd  (%r11, %rdx, 8), %xmm1
    # A[i][col]
    imulq   %r10, %rdx, %r8     # row_offset = i * stride
    leaq    (%r14, %r8, 1), %r8 # r8 = A + row_offset
    addq    %rsi, %r8           # r8 = A + row_offset + col_offset
    vmovsd  (%r8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L1_scalar_i_loop

    # Store to s[col]
    vmovsd  %xmm0, (%r15, %rsi, 1)

    incq    %rdi
    jmp     .L1_scalar_k_loop

.L1_scalar_done:
    # Update jb for next block
    addq    %rax, %rcx          # Skip the scalar elements
    cmpq    %r12, %rcx
    jl      .L1_outer
    jmp     .L1_done

.L1_vec_block:
    # Vector path: Process 8 columns at once
    vxorpd  %ymm0, %ymm0, %ymm0 # acc = 0

    movq    $0, %rdx            # i = 0
    cmpq    %r13, %rdx
    jge     .L1_store_vec

.L1_vec_inner:
    # Load r[i]
    vmovsd  (%r11, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Load A[i][jb...jb+7]
    imulq   %r10, %rdx, %r8     # offset = i * stride
    imulq   $8, %rcx, %rax      # col_offset = jb * 8
    leaq    (%r14, %r8, 1), %r8 # r8 = A + offset
    addq    %rax, %r8           # r8 = A + offset + col_offset

    vmovupd (%r8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L1_vec_inner

.L1_store_vec:
    # Store ymm0 to s + jb
    imulq   $8, %rcx, %rax
    vmovupd %ymm0, (%r15, %rax, 1)

    # Next block
    addq    $8, %rcx
    cmpq    %r12, %rcx
    jl      .L1_outer

.L1_done:
    # =====================================================================
    # Loop 2: Compute q = A * p
    # q[i] = sum_{j=0}^{m-1} A[i][j] * p[j]
    # =====================================================================

    movq    $0, %rcx            # i counter (0 to n-1)
    cmpq    %r13, %rcx
    jge     .L2_done

.L2_outer:
    vxorpd  %ymm0, %ymm0, %ymm0 # vec acc = 0
    vxorpd  %xmm1, %xmm1, %xmm1 # scalar acc = 0

    movq    $0, %rdx            # j counter (0 to m)
    cmpq    %r12, %rdx
    jge     .L2_horiz

.L2_vec_check:
    leaq    8(%rdx), %rax
    cmpq    %r12, %rax
    jne     .L2_scalar_inner

.L2_vec_inner:
    # Load A[i][j...j+7]
    imulq   %r10, %rcx, %r8     # row_offset
    imulq   $8, %rdx, %rax      # col_offset
    leaq    (%r14, %r8, 1), %r8 # r8 = A + row_offset
    addq    %rax, %r8           # r8 = A + row_offset + col_offset
    vmovupd (%r8), %ymm2

    # Load p[j...j+7]
    imulq   $8, %rdx, %rax
    vmovupd (%rbp, %rax, 1), %ymm3

    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    addq    $8, %rdx
    cmpq    %r12, %rdx
    jl      .L2_vec_check
    jmp     .L2_horiz

.L2_scalar_inner:
    # Process remaining m - rdx elements
    movq    %rdx, %r9           # r9 = j

.L2_scalar_j_loop:
    cmpq    %r12, %r9
    jge     .L2_horiz

    # Load A[i][j]
    imulq   %r10, %rcx, %r8     # row_offset
    imulq   $8, %r9, %rax       # col_offset
    leaq    (%r14, %r8, 1), %r8
    addq    %rax, %r8
    vmovsd  (%r8), %xmm2

    # Load p[j]
    imulq   $8, %r9, %rax
    vmovsd  (%rbp, %rax, 1), %xmm3

    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    incq    %r9
    jmp     .L2_scalar_j_loop

.L2_horiz:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    # Now xmm0 has 4 partial sums: [a, b, c, d]
    # Add [c, d] to [a, b]
    movhlps %xmm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    # Now [a+c, b+d, ...]
    # Add [b+d] to [a+c]
    movhlps %xmm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0

    # Add scalar accumulator xmm1 to result xmm0 (lane 0)
    vaddsd  %xmm1, %xmm0, %xmm0

    # Store to q[i]
    vmovsd  %xmm0, (%rbx, %rcx, 8)

    incq    %rcx
    cmpq    %r13, %rcx
    jl      .L2_outer

.L2_done:
    # Epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
