# jacobi1d - x86-64 AT&T syntax, System V ABI
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    testq   %rdi, %rdi
    jle     .Lret

    movq    %rsi, %r8
    subq    $1, %r8            # r8 = n-1 (exclusive upper bound for index i)
    cmpq    $1, %r8
    jle     .Lret              # no interior points to process

    movsd   .Lthree(%rip), %xmm1   # xmm1 = 3.0, kept live across the loops

.Ltime_loop:
    # ---- pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3  for i = 1 .. n-2 ----
    movq    $1, %r9
.Lloop1:
    cmpq    %r8, %r9
    jge     .Lend1
    leaq    (%rdx,%r9,8), %r10
    movsd   -8(%r10), %xmm0
    addsd   (%r10), %xmm0
    addsd   8(%r10), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx,%r9,8)
    incq    %r9
    jmp     .Lloop1
.Lend1:

    # ---- pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3  for i = 1 .. n-2 ----
    movq    $1, %r9
.Lloop2:
    cmpq    %r8, %r9
    jge     .Lend2
    leaq    (%rcx,%r9,8), %r10
    movsd   -8(%r10), %xmm0
    addsd   (%r10), %xmm0
    addsd   8(%r10), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx,%r9,8)
    incq    %r9
    jmp     .Lloop2
.Lend2:

    decq    %rdi
    jg      .Ltime_loop

.Lret:
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthree:
    .double 3.0
