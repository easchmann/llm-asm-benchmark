# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI:
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step is two passes:
#   pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3,  1 <= i <= n-2
#   pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3,  1 <= i <= n-2
# Passes alternate source/destination by swapping rdx and rcx.
# Boundary elements 0 and n-1 are never written.

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

jacobi1d:
    testq   %rdi, %rdi
    jle     .Lret                  # tsteps <= 0: nothing to do
    cmpq    $3, %rsi
    jl      .Lret                  # n < 3: nothing to do (defensive)

    leaq    -2(%rsi), %r9          # r9 = last interior index (n-2)
    vmovsd  .LC3(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15    # ymm15 = {3.0, 3.0, 3.0, 3.0}

    movq    %rdi, %r8
    addq    %r8, %r8               # r8 = number of passes = 2*tsteps

.Lpass:
    movq    $1, %r10               # i = 1

# ---- 4-wide vector loop: handles i .. i+3 while i+3 <= n-2 ----
.Lvec:
    leaq    3(%r10), %r11
    cmpq    %r9, %r11
    jg      .Ltail

    vmovupd -8(%rdx,%r10,8), %ymm0      # A[i-1 .. i+2]
    vaddpd  (%rdx,%r10,8), %ymm0, %ymm0  # + A[i   .. i+3]
    vaddpd  8(%rdx,%r10,8), %ymm0, %ymm0 # + A[i+1 .. i+4]
    vdivpd  %ymm15, %ymm0, %ymm0         # / 3.0
    vmovupd %ymm0, (%rcx,%r10,8)         # store dst[i .. i+3]

    addq    $4, %r10
    jmp     .Lvec

# ---- scalar tail: remaining i up to n-2 ----
.Ltail:
    cmpq    %r9, %r10
    jg      .Lpass_end

    vmovsd  -8(%rdx,%r10,8), %xmm0
    vaddsd  (%rdx,%r10,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%r10,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r10,8)

    incq    %r10
    jmp     .Ltail

.Lpass_end:
    xchgq   %rdx, %rcx             # swap source and destination
    decq    %r8
    jnz     .Lpass

    vzeroupper
.Lret:
    ret

    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
