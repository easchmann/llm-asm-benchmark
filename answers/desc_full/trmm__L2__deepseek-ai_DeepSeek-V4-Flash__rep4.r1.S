/* trmm: B = alpha * A^T * B
 * A is m x m unit lower triangular, row-major (only strictly lower stored)
 * B is m x n, row-major, input/output
 *   A^T B : element (i,j) = sum_{k=i}^{m-1} A[k][i] * B[k][j]
 *          (since A is lower triangular, A^T is upper triangular)
 *   A[k][i] for k > i is stored at A[k*m + i] (row k, col i)
 *   Diagonal of A is 1 (not stored), so A[i][i] = 1.
 */

.text
.globl trmm
.type trmm, @function

trmm:
    # rdi = m, rsi = n, xmm0 = alpha
    # rdx = A, rcx = B
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           # align stack

    # Save alpha (double in xmm0) – we will need it later
    # Keep in xmm6 (non-volatile vector register)
    vmovsd  %xmm0, %xmm6, %xmm6

    # Convert m,n to 64-bit for arithmetic
    movq    %rdi, %r10         # r10 = m
    movq    %rsi, %r11         # r11 = n

    # Quick exit if n == 0 (though spec says n>=1, but safe)
    testq   %r11, %r11
    jz      .Ldone

    # We'll iterate i from 0 to m-1 (each row of output)
    movq    $0, %r8            # i = 0
.Li_loop:
    # Compute B[i][j] for j = 0..n-1
    # B[i][j] = alpha * ( sum_{k=i}^{m-1} A[k][i] * B[k][j] )
    # Since A[i][i] = 1, the k=i term gives alpha * B[i][j]
    movq    %r8, %r12          # r12 = i
    imulq   %r11, %r12         # r12 = i*n (base for row i of B)

    # Initialize all columns of B[i] to alpha * B[i][*]
    # Use vector loop over columns: iterate j in blocks of 4 (double) with AVX2
    leaq    (%rcx,%r12,8), %r13    # r13 = &B[i][0]
    movq    %r13, %r14         # will update while adding contributions

    # Make a vector of alpha replicated
    vbroadcastsd %xmm6, %ymm7   # ymm7 = {alpha, alpha, alpha, alpha}

    # First multiply B[i][0..n-1] by alpha (elementwise)
    xorq    %r15, %r15         # j = 0
.Lalpha_loop:
    vmovupd (%r14,%r15,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r15,8)
    addq    $4, %r15
    cmpq    %r11, %r15
    jl      .Lalpha_loop

    # Now handle k = i+1 .. m-1 : add alpha * A[k][i] * B[k][*]
    movq    %r8, %r9           # k = i+1
    incq    %r9
    # If k == m, skip (i.e., no strictly lower)
    cmpq    %r10, %r9
    jge     .Lnext_i

.Lk_loop:
    # A[k][i] = A[k*m + i]
    movq    %r9, %rax
    imulq   %r10, %rax         # rax = k*m
    addq    %r8, %rax          # + i
    leaq    (%rdx,%rax,8), %rax    # &A[k][i]
    vmovsd  (%rax), %xmm0      # xmm0 = A[k][i]
    vbroadcastsd %xmm0, %ymm0  # replicate to 4 doubles

    # B[k] row base
    movq    %r9, %rax
    imulq   %r11, %rax         # k*n
    leaq    (%rcx,%rax,8), %rax    # &B[k][0]

    # Update B[i][j] += alpha * A[k][i] * B[k][j] for j in blocks of 4
    xorq    %r15, %r15         # j = 0
.Lupdate_loop:
    vmovupd (%r14,%r15,8), %ymm1   # B[i][j]
    vmovupd (%rax,%r15,8), %ymm2   # B[k][j]
    vmulpd  %ymm0, %ymm2, %ymm2    # A[k][i]*B[k][j]
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r15,8)
    addq    $4, %r15
    cmpq    %r11, %r15
    jl      .Lupdate_loop

    incq    %r9
    cmpq    %r10, %r9
    jl      .Lk_loop

.Lnext_i:
    incq    %r8                # i++
    cmpq    %r10, %r8
    jl      .Li_loop

.Ldone:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
