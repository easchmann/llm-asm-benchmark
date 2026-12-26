# heat3d: void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64 calling convention:
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Element (i,j,k) of array X lives at byte offset 8*((i*n + j)*n + k).
# The update is
#   dst = C + 0.125*(ip - 2C + im) + 0.125*(jp - 2C + jm) + 0.125*(kp - 2C + km)
#       = 0.125*(sum of 6 neighbours + 2*C)
# which is what the code computes.  The innermost (k) loop is vectorized
# with AVX, 4 doubles per iteration, with a scalar epilogue.

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              # rbx = tsteps remaining
        movq    %rsi, %r12              # r12 = n
        movq    %rdx, %r13              # r13 = A
        movq    %rcx, %r14              # r14 = B
        movq    %r12, %rax
        imulq   %rax, %rax              # rax = n*n
        leaq    (,%rax,8), %rbp         # rbp = 8*n*n   (i stride in bytes)
        leaq    (,%r12,8), %r15         # r15 = 8*n     (j stride in bytes)
        vbroadcastsd .Lc8th(%rip), %ymm15   # all lanes = 0.125

.Ltloop:
        movq    %r13, %r8               # r8 = src = A
        movq    %r14, %r9
        subq    %r13, %r9               # r9 = delta = B - A
.Lphase:                                # dst address == src address + r9
        leaq    (%r8,%rbp), %r10        # r10 = &src[1][0][0]
        movq    %r12, %rdi
        subq    $2, %rdi                # i = 1 .. n-2   (n-2 iterations)
.Li:
        leaq    (%r10,%r15), %r11       # r11 = &src[i][1][0]
        movq    %r12, %rsi
        subq    $2, %rsi                # j = 1 .. n-2   (n-2 iterations)
.Lj:
        leaq    8(%r11), %rax           # rax = q = &src[i][j][1]
        movq    %r12, %rcx
        subq    $2, %rcx                # k count = n-2
        cmpq    $4, %rcx
        jl      .Lscal                  # tiny interior: all scalar
        .p2align 4
.Lvec:                                  # ... process 4 doubles ...
        movq    %rax, %rdx
        subq    %r15, %rdx              # rdx = q - 8n = &src[i][j-1][k]
        vmovupd (%rdx), %ymm0           # (i, j-1, k)
        vmovupd (%rdx,%r15,1), %ymm1    # center C
        vmovupd -8(%rdx,%r15,1), %ymm2  # (i, j, k-1)
        vmovupd 8(%rdx,%r15,1), %ymm3   # (i, j, k+1)
        vmovupd (%rdx,%r15,2), %ymm4    # (i, j+1, k)
        movq    %rax, %rdx
        subq    %rbp, %rdx              # rdx = q - 8nn = &src[i-1][j][k]
        vmovupd (%rdx), %ymm5           # (i-1, j, k)
        vmovupd (%rdx,%rbp,2), %ymm6    # (i+1, j, k)
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm2, %ymm2
        vaddpd  %ymm6, %ymm2, %ymm2     # sum of 6 neighbours
        vaddpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2     # + 2*C
        vmulpd  %ymm15, %ymm2, %ymm2    # * 0.125
        vmovupd %ymm2, (%rax,%r9,1)     # store into dst
        addq    $32, %rax
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lvec
        testq   %rcx, %rcx
        jz      .Lkdone
.Lscal:                                 # ... process 1 double ...
        movq    %rax, %rdx
        subq    %r15, %rdx
        vmovsd  (%rdx), %xmm0
        vmovsd  (%rdx,%r15,1), %xmm1    # center C
        vmovsd  -8(%rdx,%r15,1), %xmm2
        vmovsd  8(%rdx,%r15,1), %xmm3
        vmovsd  (%rdx,%r15,2), %xmm4
        movq    %rax, %rdx
        subq    %rbp, %rdx
        vmovsd  (%rdx), %xmm5
        vmovsd  (%rdx,%rbp,2), %xmm6
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm5, %xmm2, %xmm2
        vaddsd  %xmm6, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  %xmm2, (%rax,%r9,1)
        addq    $8, %rax
        subq    $1, %rcx
        jnz     .Lscal
.Lkdone:
        addq    %r15, %r11              # next j row
        subq    $1, %rsi
        jnz     .Lj
        addq    %rbp, %r10              # next i slice
        subq    $1, %rdi
        jnz     .Li
        # switch roles for the second half of the timestep
        cmpq    %r14, %r8
        je      .Lphasedone             # just did B -> A: timestep finished
        addq    %r9, %r8                # src = A + (B - A) = B
        negq    %r9                     # delta = A - B
        jmp     .Lphase
.Lphasedone:
        subq    $1, %rbx
        jnz     .Ltloop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata.cst8, "aM", @progbits, 8
        .align 8
.Lc8th:
        .double 0.125
