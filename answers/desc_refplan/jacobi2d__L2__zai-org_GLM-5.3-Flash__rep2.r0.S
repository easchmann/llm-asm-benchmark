# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# x86-64 Linux, System V ABI, GNU assembler (AT&T syntax).
# Uses AVX/AVX2 (256-bit), no AVX-512, no calls.

    .globl  jacobi2d

    .section .rodata
    .align  32
.Lc02:
    .double 0.2, 0.2, 0.2, 0.2

    .section .text
    .p2align 4
jacobi2d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    addq    %rdi, %rdi              # rdi = 2 * tsteps half-steps
    leaq    -1(%rsi), %r13          # r13 = n - 1 (row and column limits)

    vbroadcastsd .Lc02(%rip), %ymm15   # ymm15 = 0.2 broadcast

.Lhalf:
    # rdx = source array, rcx = destination array for this half-step.
    # Row pointers:
    #   rbx = source row i-1
    #   r10 = source row i
    #   r12 = source row i+1
    #   r11 = destination row i
    # Start at i = 1:
    movq    %rdx, %rbx              # row 0
    leaq    (%rdx,%rsi,8), %r10     # row 1
    leaq    (%r10,%rsi,8), %r12     # row 2
    leaq    (%rcx,%rsi,8), %r11     # destination row 1

    movq    $1, %r8                 # r8 = row index i

.Lrow:
    cmpq    %r13, %r8               # while i < n - 1
    jae     .Lrowdone

    # Vector end: rax = 1 + ((n - 2) & ~3)
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    addq    $1, %rax

    movq    $1, %r9                 # r9 = column index j, start 1

.Lvec:
    cmpq    %rax, %r9               # while j < vector end
    jae     .Lvecedone

    vmovups (%r10,%r9,8), %ymm0     # centre
    vmovups -8(%r10,%r9,8), %ymm1   # left
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovups 8(%r10,%r9,8), %ymm2    # right
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovups (%r12,%r9,8), %ymm1     # below (row i+1)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovups (%rbx,%r9,8), %ymm1     # above (row i-1)
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0    # * 0.2
    vmovups %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    jmp     .Lvec

.Lvecedone:
.Lscal:
    cmpq    %r13, %r9               # while j < n - 1
    jae     .Lscaldone

    vmovsd  (%r10,%r9,8), %xmm0     # centre
    vmovsd  -8(%r10,%r9,8), %xmm1   # left
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%r10,%r9,8), %xmm1    # right
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r12,%r9,8), %xmm1     # below
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rbx,%r9,8), %xmm1     # above
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0    # * 0.2
    vmovsd  %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp     .Lscal

.Lscaldone:
    # Advance all four row pointers by 8*n bytes (next row)
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%r10,%rsi,8), %r10
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11

    incq    %r8
    jmp     .Lrow

.Lrowdone:
    # Swap source and destination for the next half-step
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf

    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size   jacobi2d, . - jacobi2d
