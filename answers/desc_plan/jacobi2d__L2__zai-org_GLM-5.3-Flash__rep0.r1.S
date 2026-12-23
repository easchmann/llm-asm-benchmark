# jacobi2d: two half-steps per timestep (A->B, then B->A), 5-point Jacobi
# stencil, m = n-2 interior points per row/dir, AVX 4-wide vector loop
# plus a scalar (<=3 element) tail. AT&T syntax, GAS, System V x86-64.
#
# Fix vs. previous version: the vector loop and the scalar tail loop were
# do-while loops that executed at least once even when their trip count
# was zero (dec wrapped to -1), running off the end of the arrays and
# segfaulting. Zero-trip guards now skip them cleanly.

    .text
    .globl jacobi2d
    .type  jacobi2d, @function

# Register assignment:
#   rbp = tsteps countdown
#   rbx = n
#   r12 = base of A
#   r13 = base of B
#   r14 = row countdown within a half-step
#   r15 = half-step parity (0: src=A dst=B, 1: src=B dst=A)
#   r8  = pu (src row i-1)
#   r9  = pc (src row i)
#   r10 = pd (src row i+1)
#   r11 = q  (dst row i)
#   rdx = row stride in bytes (8*n)
#   rdi = m = n-2
#   rax = column byte offset (8*j)
#   rcx = vector loop countdown
#   rsi = scalar tail countdown
#   ymm0/xmm0 = 0.2
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rdi, %rbp              # tsteps
    movq    %rsi, %rbx              # n
    movq    %rdx, %r12              # A
    movq    %rcx, %r13              # B
    vbroadcastsd .LC0(%rip), %ymm0 # all lanes = 0.2

    # Sanity guard (contract guarantees n >= 3, tsteps >= 1, but be safe)
    cmpq    $3, %rbx
    jl      .Ldone
    testq   %rbp, %rbp
    jz      .Ldone

.Ltimestep:
    xorl    %r15d, %r15d            # half-step parity

.Lhalf:
    # Select src/dst for this half-step
    movq    %r12, %r8               # default src = A
    movq    %r13, %r11              # default dst = B
    testq   %r15, %r15
    jz      .Lhs_sel
    movq    %r13, %r8               # second half: src = B
    movq    %r12, %r11              #              dst = A
.Lhs_sel:
    leaq    (,%rbx,8), %rdx         # rdx = 8*n (row stride)
    leaq    (%r8,%rdx), %r9         # pc = src row 1
    leaq    (%r9,%rdx), %r10        # pd = src row 2
    leaq    (%r11,%rdx), %r11       # q  = dst row 1
    leaq    -2(%rbx), %rdi          # m   = n - 2
    movq    %rdi, %r14              # row loop countdown (>= 1)

.Lrow:
    # Split m = n-2 interior columns into (m/4) vectors + (m%4) scalars
    movq    %rdi, %rcx
    shrq    $2, %rcx                # cv = m / 4 vector iterations
    movq    %rdi, %rsi
    andq    $3, %rsi                # tv = m % 4 scalar iterations
    movl    $8, %eax                # rax = 8*j, j = 1

    testq   %rcx, %rcx              # zero-trip guard for vector loop
    jz      .Ltail

.Lvloop:
    vmovupd (%r9,%rax), %ymm1       # center
    vaddpd  -8(%r9,%rax), %ymm1, %ymm1   # + left
    vaddpd  8(%r9,%rax), %ymm1, %ymm1    # + right
    vaddpd  (%r8,%rax), %ymm1, %ymm1     # + up
    vaddpd  (%r10,%rax), %ymm1, %ymm1    # + down
    vmulpd  %ymm0, %ymm1, %ymm1     # * 0.2
    vmovupd %ymm1, (%r11,%rax)
    addq    $32, %rax
    decq    %rcx
    jnz     .Lvloop

.Ltail:
    testq   %rsi, %rsi              # zero-trip guard for scalar tail
    jz      .Lnextrow

.Ltloop:
    vmovsd  (%r9,%rax), %xmm1       # center
    vaddsd  -8(%r9,%rax), %xmm1, %xmm1   # + left
    vaddsd  8(%r9,%rax), %xmm1, %xmm1    # + right
    vaddsd  (%r8,%rax), %xmm1, %xmm1     # + up
    vaddsd  (%r10,%rax), %xmm1, %xmm1    # + down
    vmulsd  %xmm0, %xmm1, %xmm1     # * 0.2
    vmovsd  %xmm1, (%r11,%rax)
    addq    $8, %rax
    decq    %rsi
    jnz     .Ltloop

.Lnextrow:
    addq    %rdx, %r8               # advance pu, pc, pd, q one row
    addq    %rdx, %r9
    addq    %rdx, %r10
    addq    %rdx, %r11
    decq    %r14
    jnz     .Lrow

    xorl    $1, %r15d               # toggle half-step parity
    jnz     .Lhalf                  # run second half-step

    decq    %rbp
    jnz     .Ltimestep

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
.LC0:
    .double 0.2
