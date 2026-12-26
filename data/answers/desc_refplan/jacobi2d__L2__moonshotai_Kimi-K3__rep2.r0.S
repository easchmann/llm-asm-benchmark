    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Register use inside the function:
#   rdi  = remaining half-steps (2*tsteps)
#   rsi  = n (kept)
#   rdx  = source array of current half-step  (A or B, swapped each half-step)
#   rcx  = destination array of current half-step
#   r8   = row index i
#   r9   = column index j
#   rax  = end of vector part: 1 + ((n-2) & -4)
#   r10  = pointer to source row i
#   rbx  = pointer to source row i-1
#   r12  = pointer to source row i+1
#   r11  = pointer to destination row i
#   r13  = row stride in bytes (8*n)
#   r14  = n-1 ( exclusive loop bound for both i and j )
#   ymm15 = 0.2 broadcast

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    addq    %rdi, %rdi                  # rdi = 2*tsteps half-steps

    vbroadcastsd .LC0(%rip), %ymm15     # ymm15 = 0.2 in all four lanes

    leaq    (,%rsi,8), %r13             # r13 = 8*n
    leaq    -1(%rsi), %r14              # r14 = n-1
    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    addq    $1, %rax                    # rax = 1 + ((n-2) & -4)

.Lhalfstep:
    # row pointers for i = 1
    leaq    (%rdx,%r13), %r10           # source row 1
    movq    %rdx, %rbx                  # source row 0
    leaq    (%rdx,%r13,2), %r12         # source row 2
    leaq    (%rcx,%r13), %r11           # destination row 1
    movq    $1, %r8                     # i = 1

.Lrow:
    movq    $1, %r9                     # j = 1
    cmpq    %rax, %r9
    jge     .Lscalar_entry              # vector part empty if rax <= 1

.Lvec:                                  # 4 columns at a time: j, j+1, j+2, j+3
    vmovupd (%r10,%r9,8), %ymm0         # centre:   src[i][j]
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0   # left:     src[i][j-1]
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0    # right:    src[i][j+1]
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0     # down:     src[i+1][j]
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0     # up:       src[i-1][j]
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r9,8)
    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvec

.Lscalar_entry:
    cmpq    %r14, %r9
    jge     .Lrowdone                   # no scalar remainder

.Lscalar:                               # one column at a time
    vmovsd  (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)
    addq    $1, %r9
    cmpq    %r14, %r9
    jl      .Lscalar

.Lrowdone:
    addq    %r13, %r10                  # advance all four row pointers by one row
    addq    %r13, %rbx
    addq    %r13, %r12
    addq    %r13, %r11
    addq    $1, %r8
    cmpq    %r14, %r8                   # while i < n-1
    jl      .Lrow

    xchgq   %rdx, %rcx                  # swap source and destination
    subq    $1, %rdi
    jnz     .Lhalfstep

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section    .note.GNU-stack,"",@progbits
