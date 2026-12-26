# jacobi1d.S -- x86-64 System V implementation of the 1-D Jacobi 3-point stencil
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# One time step = sweep(A->B) then sweep(B->A), each
#   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0   for i in [1, n-2]
# The sweep body is written once and run twice per step, swapping src/dst.
# Only caller-saved registers are used, so there is no prologue/epilogue.

    .text
    .p2align 4
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    leaq         -5(%rsi), %r10           # r10 = n - 5 : vector loop runs while i <= n-5
    leaq         -1(%rsi), %r11           # r11 = n - 1 : scalar loop runs while i <  n-1
    vbroadcastsd .LC3(%rip), %ymm7        # ymm7 = {3.0,3.0,3.0,3.0}; xmm7 low lane = 3.0

.Ltime:                                   # one outer iteration per time step (tsteps >= 1)
    movq         %rdx, %rax               # rax = src : phase 1 = A, phase 2 = B
    movq         %rcx, %r8                # r8  = dst : phase 1 = B, phase 2 = A
    movl         $2, %esi                 # two sweeps per time step

.Lsweep:
    movl         $1, %r9d                 # i = 1

    # ---- vector loop: 4 elements per iteration, runs while i <= n-5 ----
    # elements i..i+3 written (<= n-2); reads up to i+4 (<= n-1), always in bounds
.Lvector:
    cmpq         %r10, %r9                # signed: exit when i > n-5
    jg           .Lvector_done
    vmovupd      -8(%rax,%r9,8), %ymm0    # src[i-1 .. i+2]
    vmovupd      (%rax,%r9,8), %ymm1      # src[i   .. i+3]
    vmovupd      8(%rax,%r9,8), %ymm2     # src[i+1 .. i+4]
    vaddpd       %ymm1, %ymm0, %ymm0      # (left + center)
    vaddpd       %ymm2, %ymm0, %ymm0      #        + right   (C's left-associative order)
    vdivpd       %ymm7, %ymm0, %ymm0      # / 3.0  (true division, bit-identical to C)
    vmovupd      %ymm0, (%r8,%r9,8)       # dst[i .. i+3]
    addq         $4, %r9
    jmp          .Lvector
.Lvector_done:

    # ---- scalar tail: 0-3 remaining elements, runs while i < n-1 ----
.Lscalar:
    cmpq         %r11, %r9                # signed: exit when i >= n-1
    jge          .Lscalar_done
    vmovsd       -8(%rax,%r9,8), %xmm0    # src[i-1]
    vaddsd       (%rax,%r9,8), %xmm0, %xmm0   # + src[i]
    vaddsd       8(%rax,%r9,8), %xmm0, %xmm0  # + src[i+1]
    vdivsd       %xmm7, %xmm0, %xmm0      # / 3.0
    vmovsd       %xmm0, (%r8,%r9,8)       # dst[i]
    addq         $1, %r9
    jmp          .Lscalar
.Lscalar_done:

    xchgq        %rax, %r8                # swap src/dst: second sweep reads B, writes A
    decq         %rsi
    jnz          .Lsweep

    decq         %rdi                     # --tsteps; repeat while nonzero
    jnz          .Ltime

    vzeroupper                            # avoid AVX/SSE transition penalty for caller
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .double 3.0
