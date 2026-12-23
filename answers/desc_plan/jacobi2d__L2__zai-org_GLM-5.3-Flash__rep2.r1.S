# jacobi2d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX (256-bit) for the vector body, AVX/SSE scalar for the tail.

    .macro SWEEP src, dst
    # One full sweep: from matrix at \src into matrix at \dst.
    # r8 = source base, r9 = destination base (r8/r9 reserved for this).
    movq    \src, %r8
    movq    \dst, %r9
    # Pointers for interior row i = 1:
    #   r12 = source row i-1, col 1 ("up" row)
    #   r13 = source row i,   col 1 ("mid" row)
    #   r14 = source row i+1, col 1 ("down" row)
    #   r15 = destination row i, col 1
    leaq    8(%r8), %r12
    leaq    (%r12,%r11), %r13
    leaq    (%r13,%r11), %r14
    leaq    8(%r9,%r11), %r15
    movq    %rsi, %r10                  # r10 = number of interior rows (n-2)
.Lrow\@:
    movq    %rsi, %rax
    shrq    $2, %rax                    # rax = number of 4-wide vector iterations = (n-2)>>2
    movq    %rsi, %rcx
    andq    $3, %rcx                    # rcx = scalar tail count = (n-2)&3
    testq   %rax, %rax
    jz      .Ltail\@
.Lvec\@:
    # ymm2 = center, ymm3 = left, ymm0 = right, ymm1 = up, ymm4 = down
    vmovupd (%r13), %ymm2
    vmovupd -8(%r13), %ymm3
    vmovupd 8(%r13), %ymm0
    vmovupd (%r12), %ymm1
    vmovupd (%r14), %ymm4
    # (((center + left) + right) + down) + up, times 0.2  (reference left-to-right order)
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%r15)
    addq    $32, %r12
    addq    $32, %r13
    addq    $32, %r14
    addq    $32, %r15
    decq    %rax
    jnz     .Lvec\@
.Ltail\@:
    testq   %rcx, %rcx
    jz      .Lrowend\@
.Lsc\@:
    # Same stencil, one element at a time, for the 0..3 leftover columns.
    vmovsd  (%r13), %xmm1               # center
    vmovsd  -8(%r13), %xmm0             # left
    vmovsd  8(%r13), %xmm2              # right
    vmovsd  (%r14), %xmm4               # down
    vmovsd  (%r12), %xmm3               # up
    vaddsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm13, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15)
    addq    $8, %r12
    addq    $8, %r13
    addq    $8, %r14
    addq    $8, %r15
    decq    %rcx
    jnz     .Lsc\@
.Lrowend\@:
    # Pointers now sit at column n-1 of their rows. Moving to
    # (next row, col 1) is a delta of 8n - 8*(n-1) = 8 bytes per
    # column plus the row stride minus the last column offset,
    # netting 16 bytes total:
    addq    $16, %r12
    addq    $16, %r13
    addq    $16, %r14
    addq    $16, %r15
    decq    %r10
    jnz     .Lrow\@
    .endm

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    # Callee-saved registers used: rbx, rbp, r12, r13, r14, r15
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdx, %rbx                  # rbx = base of A
    movq    %rcx, %rbp                  # rbp = base of B

    # Constants: xmm13 = scalar 0.2, ymm15 = broadcast 0.2
    vmovsd  .LC02(%rip), %xmm13
    vbroadcastsd .LC02(%rip), %ymm15

    # r11 = row stride in bytes = n * 8
    movq    %rsi, %r11
    shlq    $3, %r11

    # rsi = number of interior rows/columns = n - 2 (persists for loop setup)
    leaq    -2(%rsi), %rsi
    testq   %rsi, %rsi
    jle     .Ldone                      # n <= 2: nothing to compute
    testq   %rdi, %rdi
    jle     .Ldone                      # tsteps == 0: nothing to do

.Ltimestep:
    # Per timestep: sweep A -> B, then sweep B -> A.
    SWEEP   %rbx, %rbp
    SWEEP   %rbp, %rbx
    decq    %rdi
    jnz     .Ltimestep

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.Lend:

    # .size must be evaluated while still in .text so `.` resolves
    # relative to the function's section.
    .size   jacobi2d, .Lend-jacobi2d

    .section .rodata
    .align  8
.LC02:
    .double 0.2
