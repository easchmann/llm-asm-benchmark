# jacobi2d: 2D Jacobi stencil, AVX, GNU assembler (AT&T syntax), System V ABI
# void jacobi2d(long tsteps, long n, double *A, double *B)

        .text
        .globl  jacobi2d
        .p2align 4
jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12

        # System V: tsteps = %rdi, n = %rsi, A = %rdx, B = %rcx
        lea     -1(%rsi), %rbp          # rbp = n - 1 (scalar/row loop limit)
        lea     (%rdi,%rdi), %rdi       # rdi = 2 * tsteps half-steps
        vbroadcastsd .LC0(%rip), %ymm15 # ymm15 = 0.2 broadcast

.Lhalf:
        # Half-step: %rdx = source, %rcx = destination
        lea     (%rdx,%rsi,8), %r10     # r10 = src row i     (i = 1)
        mov     %rdx, %rbx              # rbx = src row i - 1 (row 0)
        lea     (%rdx,%rsi,8), %r12
        lea     (%r12,%rsi,8), %r12     # r12 = src row i + 1 (row 2, src + 16n)
        lea     (%rcx,%rsi,8), %r11     # r11 = dst row i     (dst + 8n)

        # rax = end of vector part (exclusive) = 1 + ((n - 2) & -4)
        mov     %rsi, %rax
        sub     $2, %rax
        andq    $-4, %rax
        add     $1, %rax

        mov     $1, %r8                 # row index i = 1

.Lrow:
        mov     $1, %r9                 # column index j = 1

.Lvec:                                  # vector part: 4 doubles per iteration
        cmp     %rax, %r9
        jae     .Lscalar
        vmovupd -8(%r10,%r9,8), %ymm1   # left
        vmovupd 0(%r10,%r9,8), %ymm0    # centre
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r10,%r9,8), %ymm1    # right
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rbx,%r9,8), %ymm1     # up
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r12,%r9,8), %ymm1     # down
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)
        add     $4, %r9
        jmp     .Lvec

.Lscalar:                               # scalar part: remaining interior columns
        cmp     %rbp, %r9               # while j < n - 1
        jae     .Lnextrow
        vmovsd  -8(%r10,%r9,8), %xmm1   # left
        vmovsd  0(%r10,%r9,8), %xmm0    # centre
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  8(%r10,%r9,8), %xmm2    # right
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  (%rbx,%r9,8), %xmm1     # up
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r12,%r9,8), %xmm1     # down
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r9,8)
        inc     %r9
        jmp     .Lscalar

.Lnextrow:
        lea     (%r10,%rsi,8), %r10     # advance all four row pointers by 8*n
        lea     (%rbx,%rsi,8), %rbx
        lea     (%r12,%rsi,8), %r12
        lea     (%r11,%rsi,8), %r11
        inc     %r8
        cmp     %rbp, %r8               # row 1 .. n - 2
        jb      .Lrow

        xchg    %rdx, %rcx              # swap source and destination
        dec     %rdi
        jnz     .Lhalf

        popq    %r12
        popq    %rbp
        popq    %rbx
        vzeroupper
        ret

        .section .rodata
        .align 32
.LC0:
        .double 0.2
