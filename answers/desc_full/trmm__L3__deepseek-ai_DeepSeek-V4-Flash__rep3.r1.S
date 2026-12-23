    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Compute: B = alpha * (A^T * B), A unit lower triangular (diag = 1)
# Only A[i*m + k] with i > k is used (i row, k column in original A)
# B is overwritten in place.

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha in a callee-saved XMM register (xmm6 is callee-saved in SysV)
    movsd   %xmm0, %xmm6

    movq    %rdi, %r8               # r8  = m
    movq    %rsi, %r9               # r9  = n
    movq    %rdx, %r10              # r10 = A
    movq    %rcx, %r11              # r11 = B

    # For each row i of B (0 <= i < m):
    #   newB[i, *] = alpha * (B[i, *] + sum_{k=0}^{i-1} A[k*m + i] * B[k, *])
    # We'll process each row i, and within that, loop over columns j in chunks of 4.

    xorq    %r12, %r12              # r12 = i
.Lrow_loop:
    cmpq    %r8, %r12
    jge     .Ldone

    xorq    %r13, %r13              # r13 = j (column index)
.Lcol_loop:
    cmpq    %r9, %r13
    jge     .Lnext_row

    # Check how many columns remain: remaining = n - j
    movq    %r9, %rax
    subq    %r13, %rax              # rax = n - j
    cmpq    $4, %rax
    jl      .Lscalar_tail          # if fewer than 4, handle scalar

    # --- Process 4 columns with AVX ---
    # Load current B[i, j..j+3] as initial accumulator
    movq    %r12, %rdx
    imulq   %r9, %rdx
    addq    %r13, %rdx
    leaq    (%r11,%rdx,8), %r14    # r14 = &B[i*n + j]
    vmovupd (%r14), %ymm8          # ymm8 = B[i,j..j+3]

    # Loop over k = 0 .. i-1
    xorq    %r15, %r15             # r15 = k
.Lk_loop4:
    cmpq    %r12, %r15
    jge     .Lk_done4

    # a = A[k*m + i]
    movq    %r15, %rax
    imulq   %r8, %rax
    addq    %r12, %rax
    movsd   (%r10,%rax,8), %xmm0   # xmm0 = a
    vbroadcastsd %xmm0, %ymm1      # ymm1 = [a, a, a, a]

    # Load B[k, j..j+3]
    movq    %r15, %rdx
    imulq   %r9, %rdx
    addq    %r13, %rdx
    leaq    (%r11,%rdx,8), %r14
    vmovupd (%r14), %ymm2          # ymm2 = B[k,j..j+3]

    vfmadd231pd %ymm2, %ymm1, %ymm8   # ymm8 = ymm8 + ymm1 * ymm2

    incq    %r15
    jmp     .Lk_loop4

.Lk_done4:
    # multiply by alpha
    vbroadcastsd %xmm6, %ymm0
    vmulpd  %ymm0, %ymm8, %ymm8

    # store back
    movq    %r12, %rdx
    imulq   %r9, %rdx
    addq    %r13, %rdx
    leaq    (%r11,%rdx,8), %r14
    vmovupd %ymm8, (%r14)

    addq    $4, %r13
    jmp     .Lcol_loop

.Lscalar_tail:
    # Process remaining 1-3 columns (or 0) scalar
.Lscalar_loop:
    cmpq    %r9, %r13
    jge     .Lnext_row

    # acc = B[i, j]
    movq    %r12, %rdx
    imulq   %r9, %rdx
    addq    %r13, %rdx
    movsd   (%r11,%rdx,8), %xmm7   # xmm7 = acc

    # k loop
    xorq    %r15, %r15
.Lk_scalar:
    cmpq    %r12, %r15
    jge     .Lk_scalar_done

    # a = A[k*m + i]
    movq    %r15, %rax
    imulq   %r8, %rax
    addq    %r12, %rax
    movsd   (%r10,%rax,8), %xmm1

    # b = B[k, j]
    movq    %r15, %rdx
    imulq   %r9, %rdx
    addq    %r13, %rdx
    movsd   (%r11,%rdx,8), %xmm2

    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm7

    incq    %r15
    jmp     .Lk_scalar

.Lk_scalar_done:
    mulsd   %xmm6, %xmm7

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
