# heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V.
# Each half step computes:  out = 0.125 * (2*in_k + in_{k-1} + in_{k+1}
#                                          + in_{j-1} + in_{j+1}
#                                          + in_{i-1} + in_{i+1})
# which equals in + 0.125*(sum of six neighbors - 6*in) for the interior
# stencil.  Per time step: B <- A, then A <- B.

        .text
        .globl  heat3d
        .type   heat3d, @function
        .p2align 4
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vbroadcastsd .LC0(%rip), %ymm15     # ymm15 = {0.125 x4}

        movq    %rsi, %r11
        shlq    $3, %r11                    # r11 = j stride in bytes  (8*n)
        movq    %rsi, %r10
        imulq   %rsi, %r10
        shlq    $3, %r10                    # r10 = i stride in bytes  (8*n*n)

.Lstep:                                     # ---- one full time step ----
        movq    $2, %r8                     # two half steps per time step
.Lhalf:                                     # ---- one half step: rcx <- stencil(rdx)
        leaq    8(%rdx,%r11), %rbx          # src: element (1,1,1)
        leaq    8(%rcx,%r11), %rbp          # dst: element (1,1,1)
        leaq    -2(%rsi), %r9               # number of i values
.Li:
        leaq    -2(%rsi), %r12              # number of j values (== interior k count m)
.Lj:
        movq    %r12, %r13                  # m = n-2 interior k values
        shrq    $2, %r13                    # full 4-wide vector iterations
        movq    %r12, %rax
        andq    $3, %rax                    # scalar tail iterations
        movq    %rbx, %r14                  # p_{j-1} (same k)
        subq    %r11, %r14
        movq    %rbx, %r15                  # p_{i-1} (same j,k)
        subq    %r10, %r15

        testq   %r13, %r13
        jz      .Ltailstart
.Lvec:
        vmovupd (%rbx), %ymm0               # A[i,j,k .. k+3]
        vaddpd  %ymm0, %ymm0, %ymm0         # 2*A_k
        vaddpd  -8(%rbx), %ymm0, %ymm0      # + A_{k-1}
        vaddpd  8(%rbx), %ymm0, %ymm0       # + A_{k+1}
        vaddpd  (%r14), %ymm0, %ymm0        # + A_{j-1}
        vaddpd  (%rbx,%r11), %ymm0, %ymm0   # + A_{j+1}
        vaddpd  (%r15), %ymm0, %ymm0        # + A_{i-1}
        vaddpd  (%rbx,%r10), %ymm0, %ymm0   # + A_{i+1}
        vmulpd  %ymm15, %ymm0, %ymm0        # * 0.125
        vmovupd %ymm0, (%rbp)
        addq    $32, %rbx
        addq    $32, %rbp
        addq    $32, %r14
        addq    $32, %r15
        decq    %r13
        jnz     .Lvec

.Ltailstart:
        testq   %rax, %rax
        jz      .Lrowdone
.Ltail:
        vmovsd  (%rbx), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm0
        vaddsd  -8(%rbx), %xmm0, %xmm0
        vaddsd  8(%rbx), %xmm0, %xmm0
        vaddsd  (%r14), %xmm0, %xmm0
        vaddsd  (%rbx,%r11), %xmm0, %xmm0
        vaddsd  (%r15), %xmm0, %xmm0
        vaddsd  (%rbx,%r10), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rbp)
        addq    $8, %rbx
        addq    $8, %rbp
        addq    $8, %r14
        addq    $8, %r15
        decq    %rax
        jnz     .Ltail

.Lrowdone:
        # rbx/rbp advanced by 8*(n-2) within the row; next row (j+1) starts
        # 8*n bytes further on, i.e. exactly 16 bytes ahead from here.
        addq    $16, %rbx
        addq    $16, %rbp
        decq    %r12
        jnz     .Lj

        # finished row i: rbx/rbp sit at row (i, j=n-1); row (i+1, j=1)
        # is 16*n = 2*(8*n) bytes further on.
        addq    %r11, %rbx
        addq    %r11, %rbx
        addq    %r11, %rbp
        addq    %r11, %rbp
        decq    %r9
        jnz     .Li

        xchgq   %rdx, %rcx                  # swap source/destination
        decq    %r8
        jnz     .Lhalf
        decq    %rdi
        jnz     .Lstep

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 3
.LC0:
        .double 0.125
