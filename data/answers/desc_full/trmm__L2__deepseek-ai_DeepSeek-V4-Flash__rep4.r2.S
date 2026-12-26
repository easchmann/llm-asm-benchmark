/* trmm: B = alpha * A^T * B
 * A is m x m unit lower triangular, row-major
 * B is m x n, row-major, input/output
 * A^T B: element (i,j) = sum_{k=i}^{m-1} A[k][i] * B[k][j]
 * Since A is lower triangular, A^T is upper triangular
 * A[k][i] for k > i is stored at A[k*m + i] (row k, col i)
 * Diagonal of A is 1 (not stored), so we handle k=i separately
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
    pushq   %rbp
    subq    $8, %rsp           # align stack

    # Save alpha in xmm6 (non-volatile)
    vmovsd  %xmm0, %xmm6, %xmm6

    movq    %rdi, %r10         # r10 = m
    movq    %rsi, %r11         # r11 = n

    # We'll iterate i from 0 to m-1 (rows of output)
    xorq    %r8, %r8           # i = 0
.Li_loop:
    # Compute B[i][j] for j = 0..n-1
    # B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
    # First, multiply B[i][*] by alpha
    leaq    (%rcx,%r8,8), %r13 # r13 = &B[i][0]
    movq    %r13, %r14         # r14 = &B[i][0] (will use for updates)

    # Broadcast alpha to ymm7
    vbroadcastsd %xmm6, %ymm7

    # Multiply B[i][0..n-1] by alpha
    xorq    %r15, %r15         # j = 0
.Lalpha_loop:
    vmovupd (%r14,%r15,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%r15,8)
    addq    $4, %r15
    cmpq    %r11, %r15
    jl      .Lalpha_loop

    # Now handle k = i+1 .. m-1: add alpha * A[k][i] * B[k][*]
    movq    %r8, %r9           # k = i+1
    incq    %r9
    cmpq    %r10, %r9
    jge     .Lnext_i           # if no strictly lower entries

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
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
