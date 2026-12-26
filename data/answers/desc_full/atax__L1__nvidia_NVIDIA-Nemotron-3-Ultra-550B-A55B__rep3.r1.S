.section .text
.global atax
.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
atax:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r10        # r10 = m
    movq    %rsi, %r11        # r11 = n
    movq    %rdx, %r12        # r12 = A
    movq    %rcx, %r13        # r13 = x
    movq    %r8,  %r14        # r14 = y
    movq    %r9,  %r15        # r15 = tmp

    # Zero y array (n elements)
    vxorpd  %ymm0, %ymm0, %ymm0       # zero vector
    movq    %r11, %rax                # rax = n
    shrq    $2, %rax                  # rax = n/4 (number of full vectors)
    testq   %rax, %rax
    jz      .Lzero_remainder
    movq    %r14, %rdi                # rdi = y (destination)
.Lzero_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .Lzero_vec
.Lzero_remainder:
    movq    %r11, %rax
    andq    $3, %rax                  # rax = n % 4
    testq   %rax, %rax
    jz      .Lrow_loop_start
    # compute start of remainder: y + (n - remainder)*8
    movq    %r14, %rdi
    leaq    (%rdi,%r11,8), %rdx       # rdx = y + n*8 (end)
    subq    %rax, %rdx                # rdx = y + (n - remainder)*8
    movq    %rdx, %rdi
.Lzero_scalar:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jnz     .Lzero_scalar

.Lrow_loop_start:
    # Loop over rows i = 0 .. m-1
    xorq    %rbp, %rbp                # rbp = i (row index)
    testq   %r10, %r10
    jz      .Ldone

.Lrow_loop:
    # Compute row start pointer: A + i * n * 8
    movq    %rbp, %rax
    imulq   %r11, %rax                # rax = i * n
    leaq    (%r12,%rax,8), %rbx       # rbx = start of row i
    movq    %rbx, %rdx                # save row start in rdx for later saxpy

    # Dot product: tmp[i] = sum_j A[i][j] * x[j]
    vxorpd  %ymm1, %ymm1, %ymm1       # accumulator
    movq    %r11, %rcx                # rcx = n
    shrq    $2, %rcx                  # rcx = n/4
    testq   %rcx, %rcx
    jz      .Ldot_remainder
    movq    %r13, %r8                 # r8 = x pointer (will advance)
.Ldot_vec:
    vmovupd (%rbx), %ymm3             # load 4 elements from A row
    vmovupd (%r8), %ymm4              # load 4 elements from x
    vmulpd  %ymm4, %ymm3, %ymm3       # ymm3 = A * x
    vaddpd  %ymm3, %ymm1, %ymm1       # accumulate
    addq    $32, %rbx                 # advance row pointer
    addq    $32, %r8                  # advance x pointer
    decq    %rcx
    jnz     .Ldot_vec

.Ldot_remainder:
    movq    %r11, %rcx
    andq    $3, %rcx                  # rcx = n % 4
    testq   %rcx, %rcx
    jz      .Ldot_hsum
    # scalar remainder using xmm registers
    movq    %r13, %r8                 # reset x pointer to start? but we advanced r8. Better: compute x + (n - remainder)
    leaq    (%r13,%r11,8), %r9        # r9 = x + n*8 (end)
    subq    %rcx, %r9                 # r9 = x + (n - remainder)*8
    movq    %r9, %r8
    # also need row pointer at remainder start: we have rbx advanced by (n/4)*32, which is exactly (n - remainder)*8
    # so rbx already points to remainder start.
.Ldot_scalar:
    vmovsd  (%rbx), %xmm3
    vmovsd  (%r8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1       # xmm1 low element accumulates
    addq    $8, %rbx
    addq    $8, %r8
    decq    %rcx
    jnz     .Ldot_scalar

.Ldot_hsum:
    # Horizontal sum of ymm1 (and xmm1 low if remainder added there)
    # ymm1 = [a3, a2, a1, a0] (high to low)
    vextractf128 $1, %ymm1, %xmm3     # xmm3 = high 128 bits (a3, a2)
    vaddpd  %xmm3, %xmm1, %xmm1       # xmm1 = [a1+a3, a0+a2]
    vhaddpd %xmm1, %xmm1, %xmm1       # xmm1 = [a0+a2+a1+a3, a0+a2+a1+a3]
    vmovsd  %xmm1, (%r15,%rbp,8)      # store tmp[i] = dot product

    # Saxpy: y += tmp[i] * row_i
    # Broadcast tmp[i] to ymm5
    vbroadcastsd (%r15,%rbp,8), %ymm5

    # Restore row pointer to start
    movq    %rdx, %rbx
    # Vectorized saxpy
    movq    %r11, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Lsaxpy_remainder
    movq    %r14, %r9                 # r9 = y pointer
.Lsaxpy_vec:
    vmovupd (%rbx), %ymm3             # load 4 elements from row
    vmulpd  %ymm5, %ymm3, %ymm3       # multiply by tmp[i]
    vaddpd  (%r9), %ymm3, %ymm3       # add y (load y, add)
    vmovupd %ymm3, (%r9)              # store back to y
    addq    $32, %rbx
    addq    $32, %r9
    decq    %rcx
    jnz     .Lsaxpy_vec

.Lsaxpy_remainder:
    movq    %r11, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lnext_row
    # scalar remainder: rbx and r9 already at remainder start
.Lsaxpy_scalar:
    vmovsd  (%rbx), %xmm3
    vmulsd  %xmm5, %xmm3, %xmm3       # xmm5 low holds tmp[i]
    vaddsd  (%r9), %xmm3, %xmm3
    vmovsd  %xmm3, (%r9)
    addq    $8, %rbx
    addq    $8, %r9
    decq    %rcx
    jnz     .Lsaxpy_scalar

.Lnext_row:
    incq    %rbp
    cmpq    %r10, %rbp
    jl      .Lrow_loop

.Ldone:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size atax, .-atax
