.text
.globl mvt
.type mvt, @function
mvt:
    # ------------------------------------------------------------
    # Register mapping (System V AMD64 ABI):
    #   rdi = n
    #   rsi = x1
    #   rdx = x2
    #   rcx = y_1
    #   r8  = y_2
    #   r9  = A (row-major, n x n)
    # ------------------------------------------------------------
    # Callee-saved registers we will use: rbx, rbp, r12, r13, r14, r15
    # We only need rbx, rbp, r12, r13, r14, r15 for loop counters / pointers
    # ------------------------------------------------------------

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r14          # r14 = x1
    movq    %rdx, %r13          # r13 = x2
    movq    %rcx, %r12          # r12 = y_1
    movq    %r8,  %rbp          # rbp  = y_2
    movq    %r9,  %rbx          # rbx  = A

    testq   %r15, %r15
    jle     .Ldone              # n <= 0 (should not happen per spec, but safe)

    # We will process rows in chunks of 2 (since AVX2 YMM = 4 doubles, but we do 2 rows at a time for transpose part).
    # However, the two computations are different:
    # 1) x1 += A * y_1         (matrix-vector)
    # 2) x2 += A^T * y_2       (transpose matrix-vector)
    # We can fuse the loops over i (rows of A) to improve cache usage.
    # For each row i:
    #   Load x1[i], x2[i]
    #   Compute dot(row_i, y_1)  -> add to x1[i]
    #   Compute dot(col_i, y_2)  -> add to x2[i]   (col_i is A[0..n-1][i])
    # The second dot product accesses A column-wise -> strided access.
    # We'll vectorize the first dot product (contiguous), and handle the second with scalar or vector strided loads.
    # Since AVX2 has no efficient strided load for double, we'll do the second product with scalar loads but unrolled.

    # Let's process 2 rows at a time (i and i+1) to amortize loop overhead and allow some ILP.
    # We'll use YMM registers for 4 doubles at a time in the row dot product.

    xorl    %eax, %eax            # i = 0
    movq    %r15, %rdi            # rdi = n (keep copy)
    shrq    $1, %rdi              # rdi = n/2 (number of pairs)
    testq   %rdi, %rdi
    je      .Lodd_row             # if n == 1, skip pair loop

.Lpair_loop:
    # ---- Row i ----
    movq    %rax, %rcx            # rcx = i
    imulq   %r15, %rcx            # rcx = i * n
    leaq    (%rbx,%rcx,8), %rsi   # rsi = &A[i*n]
    movq    %rax, %rdx
    addq    $1, %rdx
    imulq   %r15, %rdx
    leaq    (%rbx,%rdx,8), %rdx   # rdx = &A[(i+1)*n]

    # Load x1[i], x1[i+1]
    vmovsd  (%r14,%rax,8), %xmm0
    vmovsd  8(%r14,%rax,8), %xmm1
    # Load x2[i], x2[i+1]
    vmovsd  (%r13,%rax,8), %xmm2
    vmovsd  8(%r13,%rax,8), %xmm3

    # We'll accumulate dot products in xmm4 (row i, y_1), xmm5 (row i+1, y_1)
    # and xmm6 (col i, y_2), xmm7 (col i+1, y_2)
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7

    # Inner loop over k (0..n-1) step 4 for row dot products
    xorl    %ecx, %ecx            # k = 0
.Linner_row:
    # Load 4 doubles from row i
    vmovupd (%rsi,%rcx,8), %ymm0
    # Load 4 doubles from row i+1
    vmovupd (%rdx,%rcx,8), %ymm1
    # Load 4 doubles from y_1
    vmovupd (%r12,%rcx,8), %ymm2
    # Multiply-add
    vfmadd231pd %ymm2, %ymm0, %ymm4   # ymm4 += ymm0 * ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm5   # ymm5 += ymm1 * ymm2

    # For column dot products: we need A[k*n + i] and A[k*n + i+1]
    # These are strided by n. We'll do scalar loads for two columns.
    # We can load y_2[k..k+3] into a YMM and broadcast? Not efficient.
    # Instead, we'll do scalar loop for column part separately? But we are already in inner loop.
    # Let's do scalar loads for column part here (2 elements per k).
    # We'll unroll by 4 for k as well.
    # Actually, we can load y_2[k] .. y_2[k+3] into GP registers or XMM.
    # But address calculation for A[k*n + i] is expensive.
    # Better: separate the two phases? But fusing saves reading A twice.
    # However, column access is strided, so cache misses dominate.
    # Let's do the row dot product vectorized in one loop, and column dot product in another loop.
    # That would read A twice (once row-wise, once column-wise). For large n, A is not in cache.
    # The problem is memory bandwidth bound anyway.
    # We'll split: first loop computes x1 += A*y_1 (row-wise, vectorized).
    # Second loop computes x2 += A^T*y_2 (column-wise, scalar but with prefetch).
    # This is simpler and likely faster due to streaming access.
    # So we abandon fused loop.

    # Let's restart with two separate loops.

    # ------------------------------------------------------------
    # Loop 1: x1 += A * y_1
    # ------------------------------------------------------------
    # We'll do this after the prologue, before loop 2.
    # But we already pushed registers and set up pointers.
    # Let's jump to a new label.

    # Actually, we haven't executed any inner loop yet; we are still in .Lpair_loop prologue.
    # We'll abort this approach and restructure.

    jmp     .Lrestructure

# ------------------------------------------------------------
# Restructured implementation:
# 1) Compute x1 += A * y_1 using AVX2 (4 doubles per iteration)
# 2) Compute x2 += A^T * y_2 using scalar with software prefetch
# ------------------------------------------------------------

.Lrestructure:
    # We have n in r15, x1 in r14, x2 in r13, y_1 in r12, y_2 in rbp, A in rbx.
    # All callee-saved registers are saved.

    # ---- Loop 1: x1 += A * y_1 ----
    # For each row i = 0..n-1:
    #   sum = x1[i]
    #   for k = 0..n-1 step 4:
    #       load A[i*n + k .. k+3] (YMM)
    #       load y_1[k .. k+3]     (YMM)
    #       sum += dot
    #   horizontal add sum, store to x1[i]

    xorl    %eax, %eax            # i = 0
.Lrow_loop:
    movq    %rax, %rcx
    imulq   %r15, %rcx            # rcx = i * n
    leaq    (%rbx,%rcx,8), %rsi   # rsi = &A[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator
    vmovsd  (%r14,%rax,8), %xmm1  # load x1[i] (low 64 bits of xmm1)
    vinsertf128 $1, %xmm1, %ymm1, %ymm1  # not needed, we'll add at end

    xorl    %edx, %edx            # k = 0
.Lrow_inner:
    vmovupd (%rsi,%rdx,8), %ymm2      # A[i*n + k]
    vmovupd (%r12,%rdx,8), %ymm3      # y_1[k]
    vfmadd231pd %ymm3, %ymm2, %ymm0   # acc += A * y_1
    addq    $4, %rdx
    cmpq    %r15, %rdx
    jne     .Lrow_inner

    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Add x1[i]
    vaddsd  (%r14,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)

    incq    %rax
    cmpq    %r15, %rax
    jne     .Lrow_loop

    # ---- Loop 2: x2 += A^T * y_2 ----
    # For each column i = 0..n-1:
    #   sum = x2[i]
    #   for k = 0..n-1:
    #       sum += A[k*n + i] * y_2[k]
    #   store sum to x2[i]
    # This is strided access on A. We'll use scalar loop with prefetch.
    # We can unroll by 4 and use prefetcht0.

    xorl    %eax, %eax            # i = 0
.Lcol_loop:
    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator (scalar double in xmm0)
    vmovsd  (%r13,%rax,8), %xmm0  # load x2[i]

    xorl    %ecx, %ecx            # k = 0
    # Prefetch first few elements of column i
    prefetcht0 (%rbx,%rax,8)      # A[0*n + i]
    prefetcht0 64(%rbx,%rax,8)    # A[8*n + i] (assuming n large)
    # We'll prefetch inside loop
.Lcol_inner:
    # Load A[k*n + i]
    movq    %rcx, %rdx
    imulq   %r15, %rdx            # rdx = k * n
    addq    %rax, %rdx            # rdx = k*n + i
    movsd   (%rbx,%rdx,8), %xmm1  # A[k*n + i]
    mulsd   (%rbp,%rcx,8), %xmm1  # * y_2[k]
    addsd   %xmm1, %xmm0

    # Prefetch next iteration (k+4)
    leaq    4(%rcx), %rdi
    cmpq    %r15, %rdi
    jae     .Lno_prefetch
    movq    %rdi, %rsi
    imulq   %r15, %rsi
    addq    %rax, %rsi
    prefetcht0 (%rbx,%rsi,8)
.Lno_prefetch:

    incq    %rcx
    cmpq    %r15, %rcx
    jne     .Lcol_inner

    vmovsd  %xmm0, (%r13,%rax,8)  # store x2[i]

    incq    %rax
    cmpq    %r15, %rax
    jne     .Lcol_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt

