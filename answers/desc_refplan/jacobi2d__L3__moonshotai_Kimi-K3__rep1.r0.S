    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps /*rdi*/, long n /*rsi*/, double *A /*rdx*/, double *B /*rcx*/)
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    addq    %rdi, %rdi              # rdi = 2*tsteps half-steps
    leaq    0(,%rsi,8), %r13        # r13 = 8*n        (row stride in bytes)
    leaq    -1(%rsi), %r14          # r14 = n-1        (interior row/col bound)
    leaq    -2(%rsi), %rax          # rax = 1 + ((n-2) & -4)
    andq    $-4, %rax               #   (end of the vector column part)
    addq    $1, %rax

    vbroadcastsd .LC02(%rip), %ymm15  # ymm15 = 0.2 in all four lanes

    # rdx = current source, rcx = current destination (swapped each half-step)
.Lhalfstep:
    leaq    (%rdx,%r13), %r10       # r10 = src row i   (starts at row 1)
    movq    %rdx, %rbx              # rbx = src row i-1 (starts at row 0)
    leaq    (%r10,%r13), %r12       # r12 = src row i+1 (starts at row 2)
    leaq    (%rcx,%r13), %r11       # r11 = dst row i   (starts at row 1)
    movl    $1, %r8d                # i = 1

.Lrow:
    cmpq    %r14, %r8               # while i < n-1
    jge     .Lrowend

    movl    $1, %r9d                # j = 1

.Lvector:                           # vector part: 4 columns per iteration
    cmpq    %rax, %r9               # while j < vector end
    jge     .Lscalar
    vmovupd (%r10,%r9,8), %ymm0     # centre: src[i][j]
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0    # + left:  src[i][j-1]
    vaddpd   8(%r10,%r9,8), %ymm0, %ymm0    # + right: src[i][j+1]
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0      # + up:    src[i-1][j]
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0      # + down:  src[i+1][j]
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)     # dst[i][j] = 0.2 * sum
    addq    $4, %r9
    jmp     .Lvector

.Lscalar:                           # scalar part: remaining interior columns
    cmpq    %r14, %r9               # while j < n-1
    jge     .Lnextrow
    vmovsd  (%r10,%r9,8), %xmm0     # same formula and same order as above
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd   8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)
    addq    $1, %r9
    jmp     .Lscalar

.Lnextrow:
    addq    %r13, %r10              # advance all four row pointers by 8*n
    addq    %r13, %rbx
    addq    %r13, %r12
    addq    %r13, %r11
    addq    $1, %r8
    jmp     .Lrow
.Lrowend:

    movq    %rdx, %r8               # swap source and destination
    movq    %rcx, %rdx              # (r8 is dead here; reused as scratch)
    movq    %r8, %rcx

    subq    $1, %rdi
    jne     .Lhalfstep

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  8
.LC02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
