.text
.globl trmm
.type trmm, @function

trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # rdi=m, rsi=n, rdx=A, rcx=B, xmm0=alpha
    # B = alpha * A^T * B, where A is m x m unit lower triangular (only strictly lower used)
    # B is m x n, overwritten in place.

    pushq   %rbx
    pushq   %r12

    # ymm0 = broadcast alpha
    vbroadcastsd %xmm0, %ymm0

    # r12 = n & ~3  (number of elements in vector part)
    movq    %rsi, %r12
    andq    $-4, %r12

    # i = 0
    movq    $0, %r9
    # r8 = B (row 0)
    movq    %rcx, %r8

.Louter:
    # i = r9, check i < m
    cmpq    %rdi, %r9
    jge     .Ldone

    # B[i] currently holds original B[i]. We want:
    # B[i] = alpha * (B[i] + sum_{k=i+1}^{m-1} A[k][i] * B[k])
    #
    # The sum part: for each k > i, add A[k][i] * B[k] to B[i]
    # Do this in-place on B[i]

    # k loop: k = i+1 to m-1
    movq    %r9, %rbx
    addq    $1, %rbx          # rbx = k = i+1

.Lkloop:
    cmpq    %rdi, %rbx
    jge     .Lkdone

    # k = rbx < m
    # Compute A[k][i] = A + 8*(k*m + i)
    # Compute B row k = B + 8*n*k

    # temp = k*m + i
    movq    %rbx, %r11
    imulq   %rdi, %r11
    addq    %r9, %r11
    salq    $3, %r11          # r11 = 8*(k*m+i)
    leaq    (%rdx, %r11), %r11  # r11 = &A[k][i]

    # Load and broadcast A[k][i]
    vmovsd  (%r11), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # B row k pointer
    movq    %rbx, %r10
    imulq   %rsi, %r10
    salq    $3, %r10
    leaq    (%rcx, %r10), %r10   # r10 = &B[k][0]

    # Vector part: for j = 0, 4, ..., r12-4
    # B[i][j] += A[k][i] * B[k][j]
    # r8 = &B[i][0], r10 = &B[k][0]
    # Use a counter for j
    movq    $0, %r13          # r13 = j (element index)
    leaq    (%r8), %r14       # r14 = &B[i][j]
    leaq    (%r10), %r15      # r15 = &B[k][j]

.Lvec_inner:
    cmpq    %r12, %r13
    jge     .Lvec_inner_done

    # Load B[k][j:j+4]
    vmovupd (%r15), %ymm3
    # Multiply by A[k][i]
    vmulpd  %ymm2, %ymm3, %ymm3
    # Add to B[i][j:j+4]
    vmovupd (%r14), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14)

    addq    $4, %r13
    addq    $32, %r14
    addq    $32, %r15
    jmp     .Lvec_inner

.Lvec_inner_done:
    # Scalar tail: for j = r12 to n-1
    # r13 = r12, continue until r13 = n
    movq    %rsi, %r13
    cmpq    %r12, %r13
    jge     .Lscalar_done    # no scalar elements

    # r14 should now point to B[i][r12]
    # r15 should point to B[k][r12]
    # Actually r14 and r15 already advanced past vector part
    # Let me recompute
    movq    %r12, %r13
    leaq    (%r8, %r12, 8), %r14   # &B[i][r12]
    leaq    (%r10, %r12, 8), %r15  # &B[k][r12]

.Lscalar_inner:
    cmpq    %rsi, %r13
    jge     .Lscalar_done

    # B[i][j] += A[k][i] * B[k][j]
    vmulsd  (%r15), %xmm2, %xmm3
    addsd   %xmm3, (%r14)

    addq    $1, %r13
    addq    $8, %r14
    addq    $8, %r15
    jmp     .Lscalar_inner

.Lscalar_done:
    addq    $1, %rbx
    jmp     .Lkloop

.Lkdone:
    # Scale B[i] by alpha
    # Vector part: j = 0 to r12-4
    movq    $0, %r13
    leaq    (%r8), %r14

.Lscale_vec:
    cmpq    %r12, %r13
    jge     .Lscale_vec_done
    vmulpd  %ymm0, (%r14), %ymm3
    vmovupd %ymm3, (%r14)
    addq    $4, %r13
    addq    $32, %r14
    jmp     .Lscale_vec

.Lscale_vec_done:
    # Scalar tail
    movq    %r12, %r13
    cmpq    %rsi, %r13
    jge     .Lscale_done
    leaq    (%r8, %r12, 8), %r14

.Lscale_scalar:
    cmpq    %rsi, %r13
    jge     .Lscale_done
    vmulsd  %xmm0, (%r14), %xmm3
    movsd   %xmm3, (%r14)
    addq    $1, %r13
    addq    $8, %r14
    jmp     .Lscale_scalar

.Lscale_done:
    # Advance to next row
    addq    $1, %r9
    # r8 += 8*n
    leaq    (%r8, %rsi, 8), %r8
    jmp     .Louter

.Ldone:
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size trmm, .-trmm
