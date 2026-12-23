# jacobi1d - 1D Jacobi stencil, two arrays per time step.
# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per time step:
#   for i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
#   for i in 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
# Boundary elements A[0], A[n-1], B[0], B[n-1] are left untouched.
#
# Register usage (all caller-saved, no callee-saved regs touched):
#   rdi : remaining tsteps counter
#   rsi : n
#   rdx : A
#   rcx : B
#   r8  : current index i (in units of doubles)
#   r9  : exclusive vector-loop bound  = n-4  (vector chunk at i covers i..i+3,
#         must satisfy i+3 <= n-2, i.e. i < n-4)
#   r10 : last interior index          = n-2  (scalar tail bound)
#   ymm15 : broadcast constant 3.0
#   ymm0/1/2, xmm0 : scratch

    .section .rodata
    .align 16
.Lthree:
    .double 3.0

    .text
    .globl jacobi1d
    .p2align 4
jacobi1d:
    /* n is at least 3, so n-4 and n-2 are fine as signed values */
    leaq    -4(%rsi), %r9            # r9 = n - 4 (vector-loop bound)
    leaq    -2(%rsi), %r10           # r10 = n - 2 (last interior index)
    vbroadcastsd .Lthree(%rip), %ymm15

.Louter:
    # ---------------- pass 1: B[1..n-2] from A ----------------
    movq    $1, %r8                  # i = 1 (first interior element)
    cmpq    %r9, %r8
    jge     .Ltail1                  # no room for a vector chunk

.Lvec1:
    vmovupd -8(%rdx,%r8,8), %ymm0    # A[i-1 .. i+2]
    vmovupd  (%rdx,%r8,8), %ymm1     # A[i   .. i+3]
    vmovupd 8(%rdx,%r8,8), %ymm2     # A[i+1 .. i+4]
    vaddpd  %ymm0, %ymm1, %ymm1      # (A[i-1]+A[i]), left-to-right like C
    vaddpd  %ymm2, %ymm1, %ymm1      # + A[i+1]
    vdivpd  %ymm15, %ymm1, %ymm1     # / 3.0
    vmovupd %ymm1, (%rcx,%r8,8)      # B[i .. i+3]
    addq    $4, %r8
    cmpq    %r9, %r8
    jl      .Lvec1

.Ltail1:
    cmpq    %r10, %r8
    jg      .Lpass2                  # nothing left for the scalar tail
.Lsc1:
    vmovsd  -8(%rdx,%r8,8), %xmm0    # A[i-1]
    vaddsd  (%rdx,%r8,8), %xmm0, %xmm0   # + A[i]
    vaddsd  8(%rdx,%r8,8), %xmm0, %xmm0  # + A[i+1]
    vdivsd  .Lthree(%rip), %xmm0, %xmm0  # / 3.0
    vmovsd  %xmm0, (%rcx,%r8,8)      # B[i]
    incq    %r8
    cmpq    %r10, %r8
    jle     .Lsc1

.Lpass2:
    # ---------------- pass 2: A[1..n-2] from B ----------------
    movq    $1, %r8                  # i = 1
    cmpq    %r9, %r8
    jge     .Ltail2

.Lvec2:
    vmovupd -8(%rcx,%r8,8), %ymm0    # B[i-1 .. i+2]
    vmovupd  (%rcx,%r8,8), %ymm1     # B[i   .. i+3]
    vmovupd 8(%rcx,%r8,8), %ymm2     # B[i+1 .. i+4]
    vaddpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vdivpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r8,8)      # A[i .. i+3]
    addq    $4, %r8
    cmpq    %r9, %r8
    jl      .Lvec2

.Ltail2:
    cmpq    %r10, %r8
    jg      .Ldone
.Lsc2:
    vmovsd  -8(%rcx,%r8,8), %xmm0    # B[i-1]
    vaddsd  (%rcx,%r8,8), %xmm0, %xmm0   # + B[i]
    vaddsd  8(%rcx,%r8,8), %xmm0, %xmm0  # + B[i+1]
    vdivsd  .Lthree(%rip), %xmm0, %xmm0  # / 3.0
    vmovsd  %xmm0, (%rdx,%r8,8)      # A[i]
    incq    %r8
    cmpq    %r10, %r8
    jle     .Lsc2

.Ldone:
    decq    %rdi                     # next time step
    jnz     .Louter

    vzeroupper
    ret
