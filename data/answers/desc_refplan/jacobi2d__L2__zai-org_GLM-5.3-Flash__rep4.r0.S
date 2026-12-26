# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# Runs tsteps Jacobi steps on the interior of an n x n matrix; each step is
# two half-steps: A -> B, then B -> A (source/destination pointers swapped).
#
# System V AMD64, GNU assembler, AT&T syntax.

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
    .p2align 4
jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    # rdi = 2 * tsteps : number of half-steps
    add     %rdi, %rdi

    # r13 = 8 * n : row stride in bytes
    mov     %rsi, %r13
    shl     $3, %r13

    # r14 = n - 1 : upper bound for interior index (rows and columns)
    lea     -1(%rsi), %r14

    # rax = 1 + ((n - 2) & ~3) : exclusive end of the vectorized column range
    lea     -2(%rsi), %rax
    and     $-4, %rax
    inc     %rax

    # ymm15 = 0.2 broadcast (never clobbered afterwards)
    vbroadcastsd .LC0(%rip), %ymm15

.Lhalf_loop:
    # Row pointers for source row i = 1 and its neighbours:
    #   rbx = source row i-1 (row 0)
    #   r10 = source row i   (row 1)
    #   r12 = source row i+1 (row 2)
    #   r11 = destination row i
    mov     %rdx, %rbx
    lea     (%rdx,%r13), %r10
    lea     (%rdx,%r13,2), %r12
    lea     (%rcx,%r13), %r11

    mov     $1, %r8               # row index i

.Lrow_loop:
    mov     $1, %r9               # column index j

.Lvec_loop:
    cmp     %rax, %r9
    jae     .Lscalar_loop
    vmovupd (%r10,%r9,8), %ymm0          # centre
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0 # + left
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0  # + right
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0   # + row i+1
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0   # + row i-1
    vmulpd  %ymm15, %ymm0, %ymm0         # * 0.2
    vmovupd %ymm0, (%r11,%r9,8)
    add     $4, %r9
    jmp     .Lvec_loop

.Lscalar_loop:
    cmp     %r14, %r9
    jae     .Lnext_row
    vmovsd  (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)
    inc     %r9
    jmp     .Lscalar_loop

.Lnext_row:
    add     %r13, %rbx
    add     %r13, %r10
    add     %r13, %r12
    add     %r13, %r11
    inc     %r8
    cmp     %r14, %r8              # while i < n - 1
    jb      .Lrow_loop

    # Swap source and destination for the next half-step
    xchg    %rdx, %rcx
    dec     %rdi
    jnz     .Lhalf_loop

    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    vzeroupper
    ret
    .size   jacobi2d, . - jacobi2d

    .section .rodata
    .align 16
.LC0:
    .double 0.2
