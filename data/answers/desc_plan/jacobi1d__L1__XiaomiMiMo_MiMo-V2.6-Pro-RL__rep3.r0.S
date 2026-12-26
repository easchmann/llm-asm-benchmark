# jacobi1d(tsteps, n, A, B) -- x86-64 AVX2, GNU as / AT&T, System V AMD64
#
#   repeat tsteps times:
#       for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
#       for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
#
# Two sweeps per timestep share one body; the source/destination roles are
# exchanged with an xchg of the base pointers plus a 2-iteration sweep counter.

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        # rdi = tsteps, rsi = n, rdx = A, rcx = B
        cmpq    $3, %rsi
        jl      .Lret               # n < 3: no interior points
        cmpq    $1, %rdi
        jl      .Lret               # tsteps <= 0: nothing to do

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdx, %r12          # r12 = source base  (A first sweep)
        movq    %rcx, %r13          # r13 = dest   base  (B first sweep)
        movq    %rsi, %rbx
        subq    $2, %rbx            # rbx = m = n - 2  (>= 1)

        vbroadcastsd .LC0(%rip), %ymm7   # 3.0 in all 4 lanes

        .p2align 4
.Ltimestep:
        movq    $2, %r14            # two sweeps per timestep

.Lsweep:
        # ---- vector phase: writes dst[i] for i = 1 .. (m & ~3) ----------
        movq    %rbx, %r10
        andq    $-4, %r10           # r10 = b = m & ~3 = 4*(m>>2)
        leaq    8(%r12), %rax       # pS   = src + 8
        leaq    8(%r13), %r8        # pD   = dst + 8
        leaq    8(%r13,%r10,8), %r9 # pEnd = dst + 8*(b+1)   (end-exclusive)
        cmpq    %r9, %r8
        jae     .Lscalar            # b == 0 -> no full vector group

        .p2align 4
.Lvloop:
        vmovupd -8(%rax), %ymm0     # src[4t .. 4t+3]
        vmovupd (%rax), %ymm1       # src[4t+1 .. 4t+4]
        vmovupd 8(%rax), %ymm2      # src[4t+2 .. 4t+5]
        vaddpd  %ymm1, %ymm0, %ymm3 # (a + b)  elementwise
        vaddpd  %ymm2, %ymm3, %ymm3 # ((a + b) + c)
        vdivpd  %ymm7, %ymm3, %ymm3 # ... / 3.0
        vmovupd %ymm3, (%r8)        # dst[4t+1 .. 4t+4]
        addq    $32, %rax
        addq    $32, %r8
        cmpq    %r9, %r8
        jb      .Lvloop

.Lscalar:
        # ---- scalar tail: writes dst[i] for i = b+1 .. m ---------------
        movq    %rbx, %r10
        andq    $3, %r10            # r10 = cnt = m & 3
        movq    %rbx, %r11
        andq    $-4, %r11           # r11 = b
        leaq    (%r12,%r11,8), %rax # pS = src + 8*b  (src[i-1] of first i)
        leaq    8(%r13,%r11,8), %r8 # pD = dst + 8*(b+1)
        testq   %r10, %r10
        jz      .Lswap

.Lsloop:
        vmovsd  (%rax), %xmm0       # src[i-1]
        vmovsd  8(%rax), %xmm1      # src[i]
        vmovsd  16(%rax), %xmm2     # src[i+1]
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  .LC0(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)        # dst[i]
        addq    $8, %rax
        addq    $8, %r8
        decq    %r10
        jnz     .Lsloop

.Lswap:
        xchg    %r12, %r13          # swap src/dest roles for the next sweep
        decq    %r14
        jg      .Lsweep

        decq    %rdi
        jg      .Ltimestep

        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
.Lret:
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 3
.LC0:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
