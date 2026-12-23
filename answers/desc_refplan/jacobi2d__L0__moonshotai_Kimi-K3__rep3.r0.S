    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step is two identical stencil passes (A->B, then B->A),
# so we run 2*tsteps half-steps, swapping the source/destination
# pointers after each one.
#
# Register use:
#   rdi  = half-step counter (2*tsteps)
#   rsi  = n
#   rdx  = source array for current half-step
#   rcx  = destination array for current half-step
#   r13  = n - 1 (loop bounds)
#   rax  = vector column end: 1 + ((n-2) & -4)
#   r8   = i (row index, 1 .. n-2)
#   r9   = j (column index)
#   r10  = source row i
#   rbx  = source row i-1
#   r12  = source row i+1
#   r11  = destination row i
#   ymm15 = 0.2 in all four lanes

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    addq    %rdi, %rdi              # rdi = 2 * tsteps half-steps
    leaq    -1(%rsi), %r13          # r13 = n - 1
    leaq    -2(%rsi), %rax          # rax = n - 2
    andq    $-4, %rax               #       (n - 2) rounded down to multiple of 4
    addq    $1, %rax                #       vector part runs while j < rax

    vbroadcastsd .LC0(%rip), %ymm15 # ymm15 = {0.2, 0.2, 0.2, 0.2}

.Lhalfstep:
    # Point at row 1 and its neighbours.
    movq    %rdx, %rbx              # rbx = &src[0][0]  (row i-1)
    leaq    (%rdx,%rsi,8), %r10     # r10 = &src[1][0]  (row i)
    leaq    (%r10,%rsi,8), %r12     # r12 = &src[2][0]  (row i+1)
    leaq    (%rcx,%rsi,8), %r11     # r11 = &dst[1][0]
    movl    $1, %r8d                # i = 1

.Lrowloop:
    # ---- vector part: four columns per iteration ----
    movl    $1, %r9d                # j = 1
    cmpq    %rax, %r9
    jae     .Lscalar_start          # fewer than 4 interior columns
.Lvector:
    vmovupd (%r10,%r9,8), %ymm0     # centre: A[i][j..j+3]
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0    # + A[i][j-1..]
    vaddpd   8(%r10,%r9,8), %ymm0, %ymm0    # + A[i][j+1..]
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0      # + A[i+1][j..]
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0      # + A[i-1][j..]
    vmulpd  %ymm15, %ymm0, %ymm0            # * 0.2
    vmovupd %ymm0, (%r11,%r9,8)     # dst[i][j..j+3] = result
    addq    $4, %r9
    cmpq    %rax, %r9
    jb      .Lvector

.Lscalar_start:
    cmpq    %r13, %r9               # any remaining columns (j < n-1)?
    jae     .Lrowdone
.Lscalar:
    vmovsd  (%r10,%r9,8), %xmm0     # centre: A[i][j]
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0    # + A[i][j-1]
    vaddsd   8(%r10,%r9,8), %xmm0, %xmm0    # + A[i][j+1]
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0      # + A[i+1][j]
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0      # + A[i-1][j]
    vmulsd  %xmm15, %xmm0, %xmm0            # * 0.2
    vmovsd  %xmm0, (%r11,%r9,8)
    addq    $1, %r9
    cmpq    %r13, %r9
    jb      .Lscalar

.Lrowdone:
    addq    $1, %r8                 # i++
    leaq    (%r10,%rsi,8), %r10     # advance all four row pointers by 8*n
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11
    cmpq    %r13, %r8               # while i < n - 1
    jb      .Lrowloop

    # Swap source and destination, then do the next half-step.
    movq    %rdx, %r9
    movq    %rcx, %rdx
    movq    %r9, %rcx
    subq    $1, %rdi
    jne     .Lhalfstep

    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
