# jacobi2d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V.
#
#jacobi2d:
#    for (long t = 0; t < tsteps; t++) {
#        for (long i = 1; i < n - 1; i++)
#            for (long j = 1; j < n - 1; j++)
#                B[i*n+j] = 0.2 * (A[i*n+j] + A[i*n+j-1] + A[i*n+j+1]
#                                  + A[(i+1)*n+j] + A[(i-1)*n+j]);
#        for (long i = 1; i < n - 1; i++)
#            for (long j = 1; j < n - 1; j++)
#                A[i*n+j] = 0.2 * (B[i*n+j] + B[i*n+j-1] + B[i*n+j+1]
#                                  + B[(i+1)*n+j] + B[(i-1)*n+j]);
#    }
#
# Implementation: tsteps half-step pairs; each half-step streams from the
# current source (rdx) into the current destination (rcx), which are swapped
# after every half-step.  Per interior row: a 4-wide AVX vector pass over
# columns 1 .. 1+((n-2) & -4)-1, then a scalar pass over the remaining
# columns up to n-2.  Border rows/columns are never written.
#
# Fix vs previous version: the vector loop is now a while-loop with the
# bound test before the body, so it runs zero times when (n-2) & -4 == 0
# (n = 3..5).  Previously the do-while form always executed one iteration,
# overwriting border columns 1..4 for tiny matrices.

        .text
        .globl  jacobi2d

        .section .rodata
        .align  8
.Lconst02:
        .quad   0x3fc999999999999a      # 0.2

        .text
        .type   jacobi2d, @function
jacobi2d:
        push    %rbx                    # callee-saved
        push    %r12
        push    %r13

        vbroadcastsd .Lconst02(%rip), %ymm15   # ymm15 = {0.2,...,0.2}

        shl     $1, %rdi                # rdi = 2 * tsteps half-steps
        lea     -1(%rsi), %r13          # r13 = n - 1 (row & column bound)

.Lhalf:                                 # ---- one half-step ----
        # source matrix: rdx, destination matrix: rcx
        mov     %rdx, %rbx              # rbx -> source row i-1 (row 0)
        lea     (%rdx,%rsi,8), %r10     # r10 -> source row i   (row 1)
        lea     (%r10,%rsi,8), %r12     # r12 -> source row i+1 (row 2)
        lea     (%rcx,%rsi,8), %r11     # r11 -> dest   row i   (row 1)
        lea     -2(%rsi), %rax
        and     $-4, %rax
        inc     %rax                    # rax = 1 + ((n - 2) & -4)
        mov     $1, %r8                 # i = 1

.Lrow:
        mov     $1, %r9                 # j = 1

        cmp     %rax, %r9               # any vector iterations?
        jae     .Lscl                   # no: go straight to scalar tail

.Lvec:                                  # ---- vector part: 4 columns ----
        vmovups (%r10,%r9,8), %ymm0         # centre  A[i][j..j+3]
        vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0 # + left  A[i][j-1..]
        vaddpd  8(%r10,%r9,8), %ymm0, %ymm0  # + right A[i][j+1..]
        vaddpd  (%r12,%r9,8), %ymm0, %ymm0   # + down  A[i+1][j..]
        vaddpd  (%rbx,%r9,8), %ymm0, %ymm0   # + up    A[i-1][j..]
        vmulpd  %ymm15, %ymm0, %ymm0        # * 0.2
        vmovups %ymm0, (%r11,%r9,8)         # B[i][j..j+3] = result
        add     $4, %r9
        cmp     %rax, %r9
        jb      .Lvec

.Lscl:                                  # ---- scalar part: 1 column ----
        vmovsd  (%r10,%r9,8), %xmm0         # centre  A[i][j]
        vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0 # + left  A[i][j-1]
        vaddsd  8(%r10,%r9,8), %xmm0, %xmm0  # + right A[i][j+1]
        vaddsd  (%r12,%r9,8), %xmm0, %xmm0   # + down  A[i+1][j]
        vaddsd  (%rbx,%r9,8), %xmm0, %xmm0   # + up    A[i-1][j]
        vmulsd  %xmm15, %xmm0, %xmm0        # * 0.2
        vmovsd  %xmm0, (%r11,%r9,8)         # B[i][j] = result
        inc     %r9
        cmp     %r13, %r9                   # while (j < n - 1)
        jb      .Lscl

        lea     (%rbx,%rsi,8), %rbx         # advance all four row pointers
        lea     (%r10,%rsi,8), %r10         # by 8*n bytes
        lea     (%r12,%rsi,8), %r12
        lea     (%r11,%rsi,8), %r11
        inc     %r8
        cmp     %r13, %r8                   # while (i < n - 1)
        jb      .Lrow

        xchg    %rdx, %rcx                  # swap source and destination
        dec     %rdi
        jnz     .Lhalf

        vzeroupper
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   jacobi2d, . - jacobi2d
