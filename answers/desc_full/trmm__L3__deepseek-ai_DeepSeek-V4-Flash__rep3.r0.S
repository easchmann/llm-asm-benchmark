    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Compute: B = alpha * (A^T * B), where A is unit lower triangular.
# Only the strictly lower triangle of A is used (below the diagonal).
# The diagonal of A is assumed to be 1 (not stored/used).
# 
# Row-major: A is m x m, B is m x n.
# We use vectorized dot products for each output element.

trmm:
    # Save registers we will use
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve alpha in xmm6 (callee-saved in SysV)
    movsd   %xmm0, %xmm6

    # We'll think of:
    #   i = row index of B (0..m-1)
    #   j = column index of B (0..n-1)
    #   k = column index of A (0..i) since A^T: (i,k) = A(k,i)
    # For each (i,j), result B[i*n + j] = alpha * sum_{k=0..i} A(k,i)*B[k*n + j]
    # Since A is unit lower triangular: A(i,i)=1, A(k,i)=0 for k>i.
    # So sum k=0..i-1 of A(k,i)*B[k*n+j] + B[i*n+j].
    # We'll update B in place: compute a new value for each row i, using original B.

    # For each j (column), process rows i from 0 to m-1.
    # But to use SIMD, we'll do column-wise: for a fixed j, we could do dot products.
    # However, for cache efficiency, we'll process row by row and for each row,
    # we loop over columns j, applying the triangular update.
    # Better: For each output row i, the new row = alpha*(B[i] + sum_{k<i} A(k,i*? )
    # Actually A^T * B: element (i,j) = sum_k A'(i,k)*B(k,j) = sum_k A(k,i)*B(k,j)
    # For k<i: A(k,i) is stored as A[k*m + i]
    # For k=i: A(i,i)=1 (ignored, we just add B[i,j])
    # For k>i: A(k,i)=0 (ignored)

    # So we can process each row i, and for each j, compute:
    # newB[i,j] = alpha * ( B[i,j] + sum_{k=0..i-1} A(k,i)*B[k,j] )

    # This is a classic triangular update. We'll do it with AVX for 4 doubles at a time.

    # Pseudo:
    # for i = 0..m-1:
    #   for j = 0..n-1 (vectorized over j):
    #       acc = B[i*n + j]
    #       for k = 0..i-1:
    #           acc += A[k*m + i] * B[k*n + j]
    #       B[i*n + j] = alpha * acc

    # Cache: for each i, we read columns of B for rows 0..i-1 and write row i.
    # So B is accessed column-wise along fixed j, but we'll do row advancement.

    # We'll implement:
    #   i loop (outer)
    #   j loop in chunks of 4 (or less)
    #   for each chunk, we have 4 accumulators.
    #   Then inner k loop.

    movq    %rdi, %r8             # r8 = m
    movq    %rsi, %r9             # r9 = n
    movq    %rdx, %r10            # r10 = A
    movq    %rcx, %r11            # r11 = B

    # r12 = i
    movq    $0, %r12
.Lrow_loop:
    cmpq    %r8, %r12
    jge     .Ldone

    # For each row i, we compute new B[i,*]
    # r13 = j (column index, step 4)
    movq    $0, %r13

.Lcol_loop:
    cmpq    %r9, %r13
    jge     .Lnext_row

    # Determine how many columns we can process in this iteration (1..4)
    movq    %r9, %rax
    subq    %r13, %rax
    cmpq    $4, %rax
    jge     .Lhave4
    # else we have 1-3 columns
    # We'll handle scalar below via fallback.
    jmp     .Lcol_loop_scalar

.Lhave4:
    # Process 4 columns: j = r13, r13+1, r13+2, r13+3
    # We'll use 4 accumulators: xmm8, xmm9, xmm10, xmm11 (all callee-saved? Actually xmm8-15 are callee-saved in SysV)
    # We'll use them.

    # Load B[i*n + r13 .. r13+3] into xmm8 (initial acc = B[i, j])
    movq    %r12, %rdx
    imulq   %r9, %rdx
    addq    %r13, %rdx
    leaq    (%r11,%rdx,8), %r14   # r14 = &B[i*n + r13]
    movupd  (%r14), %xmm8         # load 2 doubles (could use movupd for 2, but we'll do 4 with two)

    # Actually we want 4 doubles: use movupd twice or use 16-byte aligned? We'll just use two movupd on two halves.
    # But we can do unaligned 4*8=32 bytes, need vmovupd twice.
    # We'll load to xmm8 = B[i, r13], xmm9 = B[i, r13+1], xmm10 = B[i, r13+2], xmm11 = B[i, r13+3]
    # But that's messy. Better: use ymm registers. We'll use ymm8 for 4 doubles.
    # However, we must be careful: we can use AVX2. So let's use ymm registers.

    # Actually we can store the 4 accumulators in ymm8 (one register) with 4 doubles.
    # But we need to accumulate from k loop. So we'll use ymm8 as accumulator.

    # Load 4 doubles from B[i*n + r13] into ymm8
    vmovupd (%r14), %ymm8          # 32-byte load

    # Now loop over k = 0..i-1
    movq    $0, %r15              # k
.Lk_loop:
    cmpq    %r12, %r15
    jge     .Lk_done

    # Compute A[k*m + i] scalar (double)
    movq    %r15, %rax
    imulq   %r8, %rax             # k*m
    addq    %r12, %rax            # + i
    movsd   (%r10,%rax,8), %xmm0  # a = A[k*m + i]
    # Broadcast a to ymm1
    vbroadcastsd %xmm0, %ymm1

    # Load 4 doubles from B[k*n + r13] into ymm2
    movq    %r15, %rdx
    imulq   %r9, %rdx
    addq    %r13, %rdx
    leaq    (%r11,%rdx,8), %r14
    vmovupd (%r14), %ymm2

    # ymm8 += ymm1 * ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm8   # ymm8 = ymm8 + ymm1*ymm2

    incq    %r15
    jmp     .Lk_loop

.Lk_done:
    # Multiply accumulator by alpha (ymm8 *= alpha)
    # Broadcast alpha to ymm0
    vbroadcastsd %xmm6, %ymm0
    vmulpd  %ymm0, %ymm8, %ymm8

    # Store back to B[i*n + r13 .. r13+3]
    movq    %r12, %rdx
    imulq   %r9, %rdx
    addq    %r13, %rdx
    leaq    (%r11,%rdx,8), %r14
    vmovupd %ymm8, (%r14)

    # j += 4
    addq    $4, %r13
    jmp     .Lcol_loop

.Lcol_loop_scalar:
    # Process remaining 1-3 columns scalar (simpler)
    # r13 = current j
.Lscalar_loop:
    cmpq    %r9, %r13
    jge     .Lnext_row

    # Compute acc = B[i*n + j]
    movq    %r12, %rdx
    imulq   %r9, %rdx
    addq    %r13, %rdx
    movsd   (%r11,%rdx,8), %xmm7  # acc

    # for k = 0..i-1
    movq    $0, %r15
.Lscalar_k:
    cmpq    %r12, %r15
    jge     .Lscalar_k_done

    # a = A[k*m + i]
    movq    %r15, %rax
    imulq   %r8, %rax
    addq    %r12, %rax
    movsd   (%r10,%rax,8), %xmm1

    # b = B[k*n + j]
    movq    %r15, %rdx
    imulq   %r9, %rdx
    addq    %r13, %rdx
    movsd   (%r11,%rdx,8), %xmm2

    # acc += a*b
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm7

    incq    %r15
    jmp     .Lscalar_k

.Lscalar_k_done:
    # acc *= alpha
    mulsd   %xmm6, %xmm7

    # store B[i*n + j]
    movq    %r12, %rdx
    imulq   %r9, %rdx
    addq    %r13, %rdx
    movsd   %xmm7, (%r11,%rdx,8)

    incq    %r13
    jmp     .Lscalar_loop

.Lnext_row:
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
