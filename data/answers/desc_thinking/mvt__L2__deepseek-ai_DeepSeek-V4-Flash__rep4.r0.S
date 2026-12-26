    .text
    .globl mvt
mvt:
    # Function prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp             # alignment

    # Arguments:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A

    movq    %rdi, %r10           # n (could be large, use 64-bit registers)
    testq   %r10, %r10
    jle     .L_done              # if n <= 0, return

    # We'll compute:
    #   for i in 0..n-1:
    #      s1 = 0.0
    #      s2 = 0.0
    #      for j in 0..n-1:
    #          s1 += A[i*n+j] * y_1[j]
    #          s2 += A[j*n+i] * y_2[j]   (transpose access)
    #      x1[i] += s1
    #      x2[i] += s2

    xorl    %r12d, %r12d         # i = 0
.L_outer:
    cmpq    %r10, %r12           # i >= n?
    jge     .L_done

    vxorpd  %ymm0, %ymm0, %ymm0  # acc1 = 0 (for s1)
    vxorpd  %ymm1, %ymm1, %ymm1  # acc2 = 0 (for s2)

    xorl    %r13d, %r13d         # j = 0

    # Precompute base pointers for row i and column i
    movq    %r9, %rax            # A base
    imulq   %r10, %r12, %r14     # idx = i * n  (for row)
    leaq    (%rax,%r14,8), %r15  # row_ptr = A + i*n*8

    # Also compute for transposed: column i -> A + j*n + i, for each j
    # We'll compute inside the loop.

    # We'll unroll by 4 using AVX2 (load 4 doubles at a time)
.L_inner:
    cmpq    %r10, %r13
    jge     .L_inner_end

    # Check how many remaining elements
    movq    %r10, %rax
    subq    %r13, %rax           # rem = n - j
    cmpq    $4, %rax
    jl      .L_scalar

    # Vectorized, 4 elements at a time
    # ---------- s1 part ----------
    vmovupd (%r15,%r13,8), %ymm2       # A[i][j:j+3]
    vmovupd (%rcx,%r13,8), %ymm3       # y_1[j:j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm0    # acc1 += A * y1

    # ---------- s2 part: A^T contribution = A[j][i] for j..j+3
    # compute addresses: baseA + (j+k)*n + i
    # Since i is fixed in outer loop, we compute per row
    # We'll do scalar access to avoid complexity here. Doing 4 at once not trivial.
    # So we use a loop over columns in scalar for s2 -- nevertheless, we'll
    # process the vectorized j positions individually. To keep correctness,
    # we'll just do scalar accumulation for s2 here.
    movq    %r13, %r11           # jcopy
    vxorpd  %xmm4, %xmm4, %xmm4  # local s2 accumulator partial
    # Unroll for 4 positions
    movq    %r11, %rbx
    movq    %r9, %rdx
    imulq   %r10, %rbx           # jcopy*n
    addq    %r12, %rbx           # + i
    vmovsd  (%rdx,%rbx,8), %xmm5     # A[j][i]
    vmovsd  (%r8,%r11,8), %xmm6      # y2[j]
    vfmadd231sd %xmm5, %xmm6, %xmm4

    incq    %r11
    movq    %r11, %rbx
    imulq   %r10, %rbx
    addq    %r12, %rbx
    vmovsd  (%rdx,%rbx,8), %xmm5
    vmovsd  (%r8,%r11,8), %xmm6
    vfmadd231sd %xmm5, %xmm6, %xmm4

    incq    %r11
    movq    %r11, %rbx
    imulq   %r10, %rbx
    addq    %r12, %rbx
    vmovsd  (%rdx,%rbx,8), %xmm5
    vmovsd  (%r8,%r11,8), %xmm6
    vfmadd231sd %xmm5, %xmm6, %xmm4

    incq    %r11
    movq    %r11, %rbx
    imulq   %r10, %rbx
    addq    %r12, %rbx
    vmovsd  (%rdx,%rbx,8), %xmm5
    vmovsd  (%r8,%r11,8), %xmm6
    vfmadd231sd %xmm5, %xmm6, %xmm4

    # Add partial s2 to acc2 (ymm1)
    vaddsd  %xmm4, %xmm1, %xmm1

    # Advance j by 4
    addq    $4, %r13
    addq    $32, %r15            # row pointer increments by 4*8 bytes

    jmp     .L_inner

.L_scalar:
    # handle remaining 1-3 elements
    movq    %r10, %rax
    subq    %r13, %rax           # remaining
    shlq    $3, %rax
    # but we'll just loop

.L_scalar_loop:
    cmpq    %r10, %r13
    jge     .L_inner_end

    movq    %r13, %rbx
    imulq   %r10, %rbx
    addq    %r12, %rbx
    vmovsd  (%r9,%rbx,8), %xmm2      # A[i][j]
    vmovsd  (%rcx,%r13,8), %xmm3     # y1[j]
    vfmadd231sd %xmm2, %xmm3, %xmm0

    # s2 part
    movq    %r13, %rbx
    imulq   %r10, %rbx
    addq    %r12, %rbx
    vmovsd  (%r9,%rbx,8), %xmm2      # actually this is A[i][j] again — careful
    # Wait: we need A[j][i]. So index = j*n + i
    movq    %r13, %rbx
    imulq   %r10, %rbx
    addq    %r12, %rbx
    vmovsd  (%r9,%rbx,8), %xmm2
    # That's same as above? Let's check: above used rbx = j*n + i, so yes it is A[j][i].
    # So we can reuse.
    vmovsd  (%r8,%r13,8), %xmm3     # y2[j]
    vfmadd231sd %xmm2, %xmm3, %xmm1

    incq    %r13
    addq    $8, %r15
    jmp     .L_scalar_loop

.L_inner_end:
    # Add accumulated sums to x1[i], x2[i]
    vaddsd  (%rsi,%r12,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r12,8)

    vaddsd  (%rdx,%r12,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r12,8)

    incq    %r12
    jmp     .L_outer

.L_done:
    # Epilogue
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
