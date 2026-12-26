    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step consists of two identical half steps (A -> B, then B -> A),
# so the code runs 2*tsteps half steps and swaps the source/destination
# pointers after each one. Borders are never written.
#
# Register use:
#   rdi = remaining half steps, rsi = n
#   rdx = source matrix, rcx = destination matrix (swapped every half step)
#   rbx = source row i-1, r10 = source row i, r12 = source row i+1
#   r11 = destination row i
#   r8  = i, r9 = j
#   rax = n - 1 (interior loop bound, constant)
#   r13 = 1 + ((n-2) & -4) (end of the vector part, constant)
#   ymm15 = 0.2 broadcast, ymm0/xmm0 = accumulator

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    vbroadcastsd .LC0(%rip), %ymm15     # 0.2 in all lanes

    leaq    (%rdi,%rdi), %rdi           # rdi = 2 * tsteps (half-step count)

    leaq    -1(%rsi), %rax              # rax = n - 1
    leaq    -2(%rsi), %r13
    andq    $-4, %r13
    incq    %r13                        # r13 = 1 + ((n-2) & -4)

.Lhalfstep:
    # Row pointers for i = 1.
    movq    $1, %r8                     # i = 1
    movq    %rdx, %rbx                  # source row 0 (i-1)
    leaq    (%rdx,%rsi,8), %r10         # source row 1 (i)
    leaq    (%r10,%rsi,8), %r12         # source row 2 (i+1)
    leaq    (%rcx,%rsi,8), %r11         # destination row 1 (i)

.Lrowloop:
    movq    $1, %r9                     # j = 1

    # Vector part: four columns per iteration, sum in C order:
    # centre, left, right, row i+1, row i-1.
.Lvecloop:
    cmpq    %r13, %r9
    jge     .Lscalar
    vmovupd (%r10,%r9,8), %ymm0         # centre
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0    # + left  (column j-1)
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0     # + right (column j+1)
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0      # + row i+1
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0      # + row i-1
    vmulpd  %ymm15, %ymm0, %ymm0            # * 0.2
    vmovupd %ymm0, (%r11,%r9,8)
    addq    $4, %r9
    jmp     .Lvecloop

    # Scalar part: remaining columns (j while j < n-1), same sum order.
.Lscalar:
    cmpq    %rax, %r9
    jge     .Lrowdone
    vmovsd  (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)
    incq    %r9
    jmp     .Lscalar

.Lrowdone:
    # Advance all four row pointers by one row (8*n bytes).
    leaq    (%rbx,%rsi,8), %rbx
    leaq    (%r10,%rsi,8), %r10
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11
    incq    %r8
    cmpq    %rax, %r8                   # i < n - 1 ?
    jl      .Lrowloop

    # Swap source and destination for the next half step.
    xchgq   %rdx, %rcx
    subq    $1, %rdi
    jnz     .Lhalfstep

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2
