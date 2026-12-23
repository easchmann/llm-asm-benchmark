#
# void jacobi2d(long tsteps, long n, double *A, double *B);
#
# System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Row-major n x n matrices.  Every timestep
#   B <- 0.2 * (A(i,j) + A(i,j-1) + A(i,j+1) + A(i-1,j) + A(i+1,j))   (interior)
#   A <- 0.2 * (B(i,j) + B(i,j-1) + B(i,j+1) + B(i-1,j) + B(i+1,j))   (interior)
#
# Implemented with a single sweep routine executed twice per timestep
# (source/destination pointers swapped between the two sweeps), 256-bit
# AVX code covering 4 doubles per iteration and a scalar tail of at most
# 3 columns per row.
#
        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
        .p2align 4
jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              # r12 = tsteps
        movq    %rsi, %r15              # r15 = n
        movq    %rdx, %r14              # r14 = A
        movq    %rcx, %r13              # r13 = B

        cmpq    $3, %r15                # need at least one interior row/col
        jl      .Lexit
        testq   %r12, %r12
        jle     .Lexit

        vbroadcastsd .Lc02(%rip), %ymm7 # ymm7 = {0.2,0.2,0.2,0.2}

        .p2align 4
.Ltimeloop:
        movq    %r14, %rbx              # src = A      (first sweep)
        movq    %r13, %rbp              # dst = B
        movl    $2, %ecx                # two sweeps per timestep

        .p2align 4
.Lphase:
        # ---- one full sweep: rbx = src, rbp = dst --------------------
        leaq    (,%r15,8), %rsi         # rsi = row stride in bytes
        leaq    8(%rbx,%rsi), %r8       # r8  = &src[1][1]
        leaq    8(%rbp,%rsi), %rdx      # rdx = &dst[1][1]
        movq    %r8, %r9
        subq    %rsi, %r9               # r9  = &src[0][1]
        movq    %r8, %r10
        addq    %rsi, %r10              # r10 = &src[2][1]

        movq    %r15, %r11
        subq    $2, %r11                # interior rows

        .p2align 4
.Lrow:
        movq    %r15, %rdi              # interior columns
        subq    $2, %rdi
        movq    %rdi, %rax
        shrq    $2, %rax                # rax = number of 4-wide chunks
        andq    $3, %rdi                # rdi = scalar tail columns

        testq   %rax, %rax
        jz      .Lscalar

        .p2align 4
.Lvec:                                  # handles cols j..j+3, j = 1 + 4k
        vmovupd -8(%r8), %ymm0          # src[i][j-1 .. j+2]
        vaddpd  8(%r8), %ymm0, %ymm0    # + src[i][j+1 .. j+4]
        vmovupd (%r8), %ymm1            # src[i][j .. j+3]
        vaddpd  (%r10), %ymm1, %ymm1    # + src[i+1][j .. j+3]
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  (%r9), %ymm0, %ymm0     # + src[i-1][j .. j+3]
        vmulpd  %ymm7, %ymm0, %ymm0     # * 0.2
        vmovupd %ymm0, (%rdx)           # -> dst[i][j .. j+3]
        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r10
        addq    $32, %rdx
        decq    %rax
        jnz     .Lvec

.Lscalar:                               # at most 3 remaining columns
        testq   %rdi, %rdi
        jz      .Lrownext
.Lscal:
        vmovsd  (%r8), %xmm0            # src[i][j]
        vaddsd  -8(%r8), %xmm0, %xmm0   # + src[i][j-1]
        vaddsd  8(%r8), %xmm0, %xmm0    # + src[i][j+1]
        vaddsd  (%r9), %xmm0, %xmm0     # + src[i-1][j]
        vaddsd  (%r10), %xmm0, %xmm0    # + src[i+1][j]
        vmulsd  %xmm7, %xmm0, %xmm0     # * 0.2
        vmovsd  %xmm0, (%rdx)           # -> dst[i][j]
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lscal

.Lrownext:
        # after (n-2) columns the cursors point one past column n-1 of the
        # current row, so step to column 1 of the next row with 2 doubles.
        addq    $16, %r8
        addq    $16, %r9
        addq    $16, %r10
        addq    $16, %rdx
        decq    %r11
        jnz     .Lrow

        # second sweep of the timestep: B -> A
        xchgq   %rbx, %rbp
        decl    %ecx
        jnz     .Lphase

        decq    %r12
        jnz     .Ltimeloop

        vzeroupper

.Lexit:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .section .rodata
        .align  32
.Lc02:
        .double 0.2, 0.2, 0.2, 0.2

        .section .note.GNU-stack,"",@progbits
