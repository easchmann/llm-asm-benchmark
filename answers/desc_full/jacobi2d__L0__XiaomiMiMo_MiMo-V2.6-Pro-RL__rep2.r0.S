# jacobi2d(long tsteps, long n, double *A, double *B)
#
# Ping-pong implementation: 2*tsteps sweeps of "dst = Jacobi(src)" are done,
# swapping src/dst after each sweep (so pairs of sweeps correspond exactly to
# the two loops of each time step in the reference code).  Boundary rows/columns
# are never written, so the swap trick is value-equivalent to the C code.
#
# Vectorized with 256-bit AVX (4 doubles per vector); per-lane summation order
# matches the C expression (Aij + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
# exactly, and the final multiply uses 0.2 so results are bit-identical.
#
# System V ABI: rdi = tsteps, rsi = n, rdx = A, rcx = B.

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rsi, %rbx              # rbx = n
        movq    %rdi, %r15              # r15 = tsteps
        movq    %rdx, %r12              # r12 = src (A)
        movq    %rcx, %r13              # r13 = dst (B)

        cmpq    $3, %rbx                # need n >= 3
        jl      .Ldone
        testq   %r15, %r15              # tsteps >= 1
        jle     .Ldone

        vbroadcastsd .LC0(%rip), %ymm15 # ymm15 = 0.2 0.2 0.2 0.2

        movq    %rbx, %rbp
        shlq    $3, %rbp                # rbp = row stride in bytes (8*n)

        movq    %rbx, %rax
        subq    $2, %rax                # d = interior width = n - 2
        movq    %rax, %r14
        shrq    $2, %r14                # r14 = d / 4   (4-wide chunks)
        andq    $3, %rax
        movq    %rax, %rdx              # rdx = d % 4   (scalar tail count)

        addq    %r15, %r15              # r15 = 2 * tsteps sweeps

# ---------------- one sweep: dst(i,j) = 0.2*(src(i,j)+src(i,j-1)+src(i,j+1)
#                                            +src(i+1,j)+src(i-1,j)) ------------
.Lpass:
        movq    %r12, %r8               # r8  = src row i-1  (starts at row 0)
        leaq    (%r12,%rbp), %r9        # r9  = src row i    (row 1)
        leaq    (%r9,%rbp), %r10        # r10 = src row i+1  (row 2)
        leaq    (%r13,%rbp), %r11       # r11 = dst row i    (row 1)

        movq    %rbx, %rcx
        subq    $2, %rcx                # rcx = rows = n - 2

.Lrow:
        movq    %r14, %rsi              # number of 4-wide chunks
        movq    $8, %rax                # byte offset of j = 1
        testq   %rsi, %rsi
        je      .Ltail
        cmpq    $2, %rsi
        jb      .Lvec1

        .p2align 5
.Lvec2:                                 # 8 outputs per iteration
        vmovupd  -8(%r9,%rax), %ymm0    # A(i, j-1 .. j+2)
        vmovupd   0(%r9,%rax), %ymm1    # A(i, j   .. j+3)
        vmovupd   8(%r9,%rax), %ymm2    # A(i, j+1 .. j+4)
        vaddpd    %ymm0, %ymm1, %ymm1
        vaddpd    %ymm2, %ymm1, %ymm1
        vmovupd   0(%r10,%rax), %ymm3   # A(i+1, j .. j+3)
        vaddpd    %ymm3, %ymm1, %ymm1
        vmovupd   0(%r8,%rax), %ymm4    # A(i-1, j .. j+3)
        vaddpd    %ymm4, %ymm1, %ymm1
        vmulpd    %ymm15, %ymm1, %ymm1 # * 0.2
        vmovupd   %ymm1, 0(%r11,%rax)

        vmovupd  24(%r9,%rax), %ymm0    # A(i, j+3 .. j+6)
        vmovupd  32(%r9,%rax), %ymm1    # A(i, j+4 .. j+7)
        vmovupd  40(%r9,%rax), %ymm2    # A(i, j+5 .. j+8)
        vaddpd    %ymm0, %ymm1, %ymm1
        vaddpd    %ymm2, %ymm1, %ymm1
        vmovupd  32(%r10,%rax), %ymm3
        vaddpd    %ymm3, %ymm1, %ymm1
        vmovupd  32(%r8,%rax), %ymm4
        vaddpd    %ymm4, %ymm1, %ymm1
        vmulpd    %ymm15, %ymm1, %ymm1
        vmovupd   %ymm1, 32(%r11,%rax)

        addq    $64, %rax
        subq    $2, %rsi
        cmpq    $2, %rsi
        jae     .Lvec2
        testq   %rsi, %rsi
        je      .Ltail

.Lvec1:                                 # one leftover 4-wide chunk
        vmovupd  -8(%r9,%rax), %ymm0
        vmovupd   0(%r9,%rax), %ymm1
        vmovupd   8(%r9,%rax), %ymm2
        vaddpd    %ymm0, %ymm1, %ymm1
        vaddpd    %ymm2, %ymm1, %ymm1
        vmovupd   0(%r10,%rax), %ymm3
        vaddpd    %ymm3, %ymm1, %ymm1
        vmovupd   0(%r8,%rax), %ymm4
        vaddpd    %ymm4, %ymm1, %ymm1
        vmulpd    %ymm15, %ymm1, %ymm1
        vmovupd   %ymm1, 0(%r11,%rax)
        addq    $32, %rax

# ---------------- scalar tail (0 .. 3 elements) ----------------
.Ltail:
        movq    %rdx, %rdi
        testq   %rdi, %rdi
        je      .Lnextrow
.Ltloop:
        vmovsd   -8(%r9,%rax), %xmm0    # A(i, j-1)
        vmovsd    0(%r9,%rax), %xmm1    # A(i, j)
        vaddsd    %xmm0, %xmm1, %xmm1
        vmovsd    8(%r9,%rax), %xmm0    # A(i, j+1)
        vaddsd    %xmm0, %xmm1, %xmm1
        vmovsd    0(%r10,%rax), %xmm0   # A(i+1, j)
        vaddsd    %xmm0, %xmm1, %xmm1
        vmovsd    0(%r8,%rax), %xmm0    # A(i-1, j)
        vaddsd    %xmm0, %xmm1, %xmm1
        vmulsd   .LC0(%rip), %xmm1, %xmm1
        vmovsd   %xmm1, 0(%r11,%rax)
        addq    $8, %rax
        decq    %rdi
        jnz     .Ltloop

.Lnextrow:
        addq    %rbp, %r8
        addq    %rbp, %r9
        addq    %rbp, %r10
        addq    %rbp, %r11
        decq    %rcx
        jnz     .Lrow

        xchg    %r12, %r13              # swap src <-> dst for next sweep
        decq    %r15
        jnz     .Lpass

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .p2align 5
.LC0:
        .double 0.2
