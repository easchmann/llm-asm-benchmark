# trmm: in-place lower-triangular solve
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# System V x86-64 calling convention:
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A
#   rcx = B

    .globl trmm
    .type  trmm, @function

trmm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Preserve alpha in a register we can use (it's in xmm0 on entry, but we may clobber it)
    movsd   %xmm0, 40(%rbp)   # alpha at rbp+40

    # m -> r12, n -> r13, A -> r14, B -> r15
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    # r10 = row stride of A (m * 8), r11 = row stride of B (n * 8)
    leaq    (%r12, %r12*4), %r10   # 5*m ... not what we want
    movq    %r12, %rax
    shlq    $3, %rax                # rax = m*8
    movq    %rax, %r10              # r10 = m*8
    movq    %r13, %rax
    shlq    $3, %rax                # rax = n*8
    movq    %rax, %r11              # r11 = n*8

    # Outer loop over i = 0 .. m-1
    xorl    %eax, %eax              # i = 0

.L_outer:
    # i in %eax
    # For row i, for each j in 0..n-1:
    #   sum = 0
    #   for k = i+1 .. m-1:
    #       sum += A[k*m + i] * B[k*n + j]
    #   B[i*n + j] = alpha * (B[i*n + j] + sum)
    #
    # We process j from 0 to n-1.
    # To keep the k-loop efficient, note that for fixed i and varying j,
    # A[k*m + i] is independent of j. So for a fixed i, we can precompute
    # the column A[:, i] values below the diagonal and then for each j do the dot product.
    # But that requires storing them. Instead, we just do the triple loop.
    #
    # Actually, let's restructure: for fixed i, iterate j, and for each j iterate k.
    # A[k*m + i] can be loaded once per k for a given i, reused across j.
    # Let's do: for each i, for each k from i+1 to m-1, compute a_k = A[k*m + i],
    #   then for each j, accumulate into a per-j sum. But we need per-j accumulators.
    # Since n is arbitrary, we'd need O(n) storage. Not feasible without allocation.
    #
    # So we do the simple triple loop: i, j, k.

    xorl    %ecx, %ecx              # j = 0

    # Compute address of B row i: B + i * n * 8
    movq    %r13, %rdx
    imulq   %r11, %rdx              # rdx = i * n * 8  ... wait, we need i * n * 8
    # Actually: offset = i * n * 8. Let's compute properly.
    movq    %eax, %rdx
    mulq    %r11                    # rdx:rdx = i * (n*8)  -- but r11 is already n*8, so i * n * 8
    # rdx now holds i * n * 8 (low 64 bits)

.L_jloop:
    # j in %ecx
    # sum = 0.0
    xorpd   %xmm1, %xmm1

    # k = i + 1
    movl    %eax, %edx
    addl    $1, %edx                # edx = i + 1

.L_kloop:
    # Load A[k*m + i]
    # offset = k * m * 8 + i * 8 = k * (m*8) + i*8
    # r10 = m*8
    movl    %edx, %r8
    mulq    %r10                    # r8:r8 = k * m*8  ... r10 is m*8
    movl    %eax, %r9
    shlq    $3, %r9                 # r9 = i * 8
    addq    %r9, %r8                # r8 = k*m*8 + i*8
    movsd   (%r14, %r8), %xmm2      # xmm2 = A[k*m + i]

    # Load B[k*n + j]
    # offset = k * n * 8 + j * 8
    movl    %edx, %r9
    mulq    %r11                    # r9:r9 = k * n*8
    movl    %ecx, %r10              # careful, r10 was m*8... let's use different regs
    # Let me reassign to avoid clobbering r10, r11
    # Use r8, r9 as temp, but r10, r11 are needed. Let me save/restore or use other regs.
    # Actually r10 = m*8, r11 = n*8. I'll use r8 and r9 for offsets but need to be careful.

    # Let me redo: use r8 for A offset computation, r9 for B offset.
    # A offset: k * m*8 + i*8
    movl    %edx, %r8
    mulq    %r10                    # r8 = k * m*8 (low 64)
    movl    %eax, %r9
    shlq    $3, %r9
    addq    %r9, %r8
    movsd   (%r14, %r8), %xmm2      # A[k*m+i]

    # B offset: k * n*8 + j*8
    movl    %edx, %r9
    mulq    %r11                    # r9 = k * n*8
    movl    %ecx, %r10
    shlq    $3, %r10
    addq    %r10, %r9
    movsd   (%r15, %r9), %xmm3      # B[k*n+j]

    # xmm1 += xmm2 * xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    # k++
    addl    $1, %edx
    cmpl    %edx, %r12              # compare k with m
    jl      .L_kloop

    # Now B[i*n + j] = alpha * (B[i*n + j] + sum)
    # Load B[i*n + j]
    # offset = i * n*8 + j*8
    movl    %eax, %r8
    mulq    %r11                    # r8 = i * n*8
    movl    %ecx, %r9
    shlq    $3, %r9
    addq    %r9, %r8
    movsd   (%r15, %r8), %xmm2      # xmm2 = B[i*n+j]

    # xmm2 = xmm2 + xmm1
    addsd   %xmm1, %xmm2

    # xmm2 *= alpha
    movsd   40(%rbp), %xmm3
    mulsd   %xmm3, %xmm2

    # Store back
    movsd   %xmm2, (%r15, %r8)

    # j++
    addl    $1, %ecx
    cmpl    %ecx, %r13
    jl      .L_jloop

    # i++
    addl    $1, %eax
    cmpl    %eax, %r12
    jl      .L_outer

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
