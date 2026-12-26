.text
.globl trmm
.type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha

trmm:
    pushq   %rbx
    pushq   %r12

    # r12 = n & -4 (number of elements we can process with 4-element vectors)
    movq    %rsi, %r12
    andq    $-4, %r12

    # ymm0 = broadcast of alpha
    vmovsd  %xmm0, %xmm0   # just to make sure (it already is)
    vbroadcastsd %xmm0, %ymm0

    # i loop: r9 = i
    movq    $0, %r9
.Li_loop:
    cmpq    %r9, %rdi
    jge     .Li_done

    # r8 = B + i*n  (row i of B)
    leaq    (%rcx, %r9, 8), %r8   # B + i*8
    movq    %r12, %r13            # r13 = r12 (vec count)
    imulq   %rsi, %r8

    # k loop: for k = i+1 to m-1
    leaq    (%r9, $1), %r11
.Lk_loop:
    cmpq    %r11, %rdi
    jge     .Lk_done

    # Load A[k][i] = A + (k*m + i)*8
    imulq   %rdi, %r11            # r11 = k*m
    leaq    (%r11, %r9, 1), %rax  # rax = k*m + i
    movq    %r9, %r10
    addq    %r10, %rax
    leaq    (%rdx, %rax, 8), %rax

    # Broadcast A[k][i] to ymm2
    vmovsd  (%rax), %ymm2

    # r10 = B + k*n (row k of B)
    imulq   %rsi, %r10
    leaq    (%rcx, %r10, 8), %r10

    # Vector part: for j = 0; j < r12; j += 4
    # r13 = r12
    movq    %r12, %r13
    leaq    (%r8, %r13, 8), %r14   # r14 = r8 + r13*8 = end of vector region for B row i

.Lk_vec:
    cmpq    %r13, %r12
    jge     .Lk_vec_done

    # Load B[i][j..j+3]
    vmovupd (%r8), %ymm3
    # Load B[k][j..j+3]
    vmovupd (%r10), %ymm4
    # ymm3 += ymm2 * ymm4
    vpmulsd %ymm2, %ymm4, %ymm4
    vaddps  %ymm3, %ymm4, %ymm3
    # Store back to B[i][j..j+3]
    vmovupd %ymm3, (%r8)

    addq    $32, %r8
    addq    $32, %r10
    addq    $4, %r13
    jmp     .Lk_vec

.Lk_vec_done:

    # Scalar tail: for j = r12; j < n; j++
    movq    %r12, %r13
.Lk_scalar:
    cmpq    %r13, %rsi
    jge     .Lk_scalar_done

    # B[i][j] += A[k][i] * B[k][j]
    leaq    (%r8, %r13, 8), %rax
    leaq    (%r10, %r13, 8), %r14
    vmovsd  (%rax), %xmm3
    vmulsd  (%r14), %xmm2, %xmm3   # wait, this multiplies B[k][j] * A[k][i]
    vaddsd  %xmm3, (%rax), %xmm3
    movsd   %xmm3, (%rax)

    addq    $1, %r13
    jmp     .Lk_scalar

.Lk_scalar_done:

    # Restore r8 to start of row i for next k iteration
    movq    %r9, %r13
    imulq   %rsi, %r13
    leaq    (%rcx, %r13, 8), %r8

    # Advance k
    addq    $1, %r11
    jmp     .Lk_loop

.Lk_done:
    # Scale row i by alpha
    # r8 should be pointing to B row i start
    movq    %r9, %r13
    imulq   %rsi, %r13
    leaq    (%rcx, %r13, 8), %r8

    # Vector part: multiply by alpha
    movq    %r12, %r13
.Lscale_vec:
    cmpq    %r13, %r12
    jge     .Lscale_vec_done

    vmovupd (%r8), %ymm3
    vpmulsd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8)

    addq    $32, %r8
    addq    $4, %r13
    jmp     .Lscale_vec

.Lscale_vec_done:

    # Scalar tail: multiply by alpha
    movq    %r12, %r13
.Lscale_scalar:
    cmpq    %r13, %rsi
    jge     .Lscale_scalar_done

    leaq    (%r8, %r13, 8), %rax
    vmulsd  %xmm0, (%rax), %xmm3
    movsd   %xmm3, (%rax)

    addq    $1, %r13
    jmp     .Lscale_scalar

.Lscale_scalar_done:

    # Next i
    addq    $1, %r9
    jmp     .Li_loop

.Li_done:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
