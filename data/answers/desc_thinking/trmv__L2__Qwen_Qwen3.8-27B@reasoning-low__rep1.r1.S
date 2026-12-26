.text
.globl trmv

# void trmv(long n, const double *L, const double *x, double *y)
# Computes y = L*x where L is n x n lower triangular, stored row-major.
# System V calling convention: rdi=n, rsi=L, rdx=x, rcx=y

trmv:
    pushq   %r12
    movq    %rdi, %r8       # r8 = n
    movq    %rsi, %r9       # r9 = L
    movq    %rdx, %r10      # r10 = x
    movq    %rcx, %r11      # r11 = y

    xorq    %rax, %rax      # i = 0
    cmpq    $0, %r8
    jle     .Ldone

.Lrow_loop:
    # Compute pointer to row i: L + i*n*8
    movq    %r8, %rcx
    imulq   %rax, %rcx              # rcx = i * n
    leaq    (%r9, %rcx, 8), %rcx   # rcx = L + i*n*8

    # count = i + 1 (number of active elements in this row)
    leaq    1(%rax), %rdx

    # --- Vectorized part: process 4 doubles per iteration (AVX) ---
    movq    %rdx, %r12
    shrq    $2, %r12                # r12 = count / 4

    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator = 0

    testq   %r12, %r12
    jz      .Lvec_done

.Lvec_loop:
    vmovapd (%rcx), %ymm1
    vmulpd  (%r10), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rcx
    addq    $32, %r10
    decq    %r12
    jnz     .Lvec_loop
.Lvec_done:

    # Reduce ymm0 = [a0, a1, a2, a3] to scalar sum in xmm2
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [a2, a3]
    vextractf128 $0, %ymm0, %xmm2   # xmm2 = [a0, a1]
    vaddpd  %xmm1, %xmm2, %xmm2     # xmm2 = [a0+a2, a1+a3]
    movhlps %xmm2, %xmm1            # xmm1 = [_, a1+a3]
    addsd   %xmm1, %xmm2            # xmm2[0] = a0+a1+a2+a3

    # --- Remainder: 0 to 3 scalar elements ---
    movq    %rdx, %r12
    andq    $3, %r12
    testq   %r12, %r12
    jz      .Lstore

.Lrem_loop:
    movsd   (%rcx), %xmm1
    mulsd   (%r10), %xmm1
    addsd   %xmm1, %xmm2
    addq    $8, %rcx
    addq    $8, %r10
    decq    %r12
    jnz     .Lrem_loop

.Lstore:
    # Store result to y[i]: y + i*n*8
    movq    %r8, %rcx
    imulq   %rax, %rcx
    movsd   %xmm2, (%r11, %rcx, 8)

    incq    %rax
    cmpq    %r8, %rax
    jl      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r12
    ret
