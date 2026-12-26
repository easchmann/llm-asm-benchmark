# jacobi1d.S - 1D 3-point Jacobi stencil, x86-64 SysV, GNU as (AT&T syntax)
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# Register use:
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#   r8  = n-1 (exclusive upper bound of interior indices)
#   r9  = remaining time steps
#   rax = loop index i
#   r10 = scratch (loop bound test)
#   xmm7 = {3.0, 3.0}
#
# Each stage processes two interior points per iteration with SSE2 packed
# double operations, then handles an odd leftover point with scalar ops.
# Additions are performed in the same order as the scalar formula,
# (x[i-1] + x[i]) + x[i+1], and the division is by 3.0 rather than a
# multiplication by 1/3, so results match the reference bit-for-bit.

    .section .rodata
    .align 16
.LC3:
    .double 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

jacobi1d:
    test    %rdi, %rdi
    jle     .Ldone                  # tsteps <= 0: nothing to do
    cmp     $3, %rsi
    jl      .Ldone                  # n < 3: no interior points

    lea     -1(%rsi), %r8           # r8 = n-1
    mov     %rdi, %r9               # r9 = tsteps
    movsd   .LC3(%rip), %xmm7
    unpcklpd %xmm7, %xmm7           # xmm7 = {3.0, 3.0}

.Ltime:
    # ---- Stage 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1 .. n-2 ----
    mov     $1, %rax
.L1pair:
    lea     2(%rax), %r10
    cmp     %r8, %r10
    jg      .L1single               # fewer than two interior points left
    movupd  -8(%rdx,%rax,8), %xmm0  # {A[i-1], A[i]}
    movupd  (%rdx,%rax,8), %xmm1    # {A[i],   A[i+1]}
    movupd  8(%rdx,%rax,8), %xmm2   # {A[i+1], A[i+2]}
    addpd   %xmm1, %xmm0            # (A[i-1] + A[i])
    addpd   %xmm2, %xmm0            # ... + A[i+1]
    divpd   %xmm7, %xmm0
    movupd  %xmm0, (%rcx,%rax,8)
    add     $2, %rax
    jmp     .L1pair
.L1single:
    cmp     %r8, %rax
    jge     .L1end
    movsd   -8(%rdx,%rax,8), %xmm0
    addsd   (%rdx,%rax,8), %xmm0
    addsd   8(%rdx,%rax,8), %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, (%rcx,%rax,8)
.L1end:

    # ---- Stage 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1 .. n-2 ----
    mov     $1, %rax
.L2pair:
    lea     2(%rax), %r10
    cmp     %r8, %r10
    jg      .L2single
    movupd  -8(%rcx,%rax,8), %xmm0
    movupd  (%rcx,%rax,8), %xmm1
    movupd  8(%rcx,%rax,8), %xmm2
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    divpd   %xmm7, %xmm0
    movupd  %xmm0, (%rdx,%rax,8)
    add     $2, %rax
    jmp     .L2pair
.L2single:
    cmp     %r8, %rax
    jge     .L2end
    movsd   -8(%rcx,%rax,8), %xmm0
    addsd   (%rcx,%rax,8), %xmm0
    addsd   8(%rcx,%rax,8), %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, (%rdx,%rax,8)
.L2end:

    dec     %r9
    jnz     .Ltime

.Ldone:
    ret

    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
