    .text
    .globl  gesummv
    .type   gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments: x at 8(%rsp) after pushes, y at 16(%rsp)
    # After 6 pushes, stack pointer adjusted by 48 bytes; original stack was aligned
    # Original offsets: 8(%rsp) -> x, 16(%rsp) -> y (at entry)
    # After pushes: add 48 to get original offsets
    movq    56(%rsp), %r10    # x   (original 8 + 48 = 56)
    movq    64(%rsp), %r11    # y   (original 16 + 48 = 64)

    # Save n in r13
    movq    %rdi, %r13

    # Keep alpha in xmm8, beta in xmm9 (callee-saved? no, xmm8-15 are caller-saved)
    # Use xmm8 and xmm9 – but these are not preserved by convention, so we must save them
    # We'll use xmm10 and xmm11 to be safe, but still need to save them if we use them.
    # Simpler: keep alpha,beta in xmm0,xmm1 and just rebroadcast as needed.
    # alpha in xmm0, beta in xmm1

    # ------------------------------------------------------------------
    # Phase 1: tmp = A * x
    # Outer loop over rows: i = 0 .. n-1
    # r12 = i (row index)
    # r14 = pointer to row i of A
    # r15 = pointer to x (temporary)
    # Use ymm for accumulation
    xorq    %r12, %r12        # i = 0
.Lphase1_outer:
    cmpq    %r13, %r12
    jge     .Lphase1_done

    # Compute A_row = A + i*n*8
    movq    %r13, %rax
    imulq   %r12, %rax        # i*n
    shlq    $3, %rax          # *8
    leaq    (%rcx,%rax), %r14 # A_row

    # Initialize accumulator to zero: ymm2 = 0.0
    vxorpd  %ymm2, %ymm2, %ymm2  # scalar accumulator (0.0)

    # Inner loop over columns j = 0 .. n-1
    xorq    %rbx, %rbx        # j = 0
    movq    %r10, %r15        # pointer to x[0]

    # Main vectorized loop: while j+4 <= n
    # Check if at least 4 elements remain
    movq    %r13, %rax
    subq    %rbx, %rax        # n - j
    cmpq    $4, %rax
    jl      .Lphase1_scalar

.Lphase1_vec:
    # Process 4 doubles
    vmovupd (%r14,%rbx,8), %ymm3     # A[i][j..j+3]
    vmovupd (%r15,%rbx,8), %ymm4     # x[j..j+3]
    vmulpd  %ymm4, %ymm3, %ymm5      # A*x
    vaddpd  %ymm5, %ymm2, %ymm2      # accumulate

    addq    $4, %rbx
    movq    %r13, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jge     .Lphase1_vec

    # Reduce ymm2 to scalar: sum individual lanes
    # Do horizontal add first: ymm2 = (a0+a1, a2+a3, ?, ?)
    vextractf128 $1, %ymm2, %xmm3    # xmm3 = high 2 doubles
    vaddpd  %xmm3, %xmm2, %xmm2      # xmm2 = low + high pairs
    # Now xmm2 has (a0+a1, a2+a3) but we need full sum
    vhaddpd %xmm2, %xmm2, %xmm2      # xmm2 = (a0+a1+a2+a3, ...)
    vmovsd  %xmm2, %xmm6             # save scalar sum in xmm6

.Lphase1_scalar:
    # Scalar remainder loop
    cmpq    %r13, %rbx
    jge     .Lphase1_store
.Lphase1_scalar_loop:
    movsd   (%r14,%rbx,8), %xmm3     # A[i][j]
    movsd   (%r15,%rbx,8), %xmm4     # x[j]
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm6
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .Lphase1_scalar_loop

.Lphase1_store:
    # Store accumulator to tmp[i]
    movq    %r9, %rax         # tmp base
    movsd   %xmm6, (%rax,%r12,8)

    incq    %r12
    jmp     .Lphase1_outer

.Lphase1_done:

    # ------------------------------------------------------------------
    # Phase 2: y = alpha * tmp + beta * (B * x)
    # Outer loop over rows
    xorq    %r12, %r12        # i = 0
.Lphase2_outer:
    cmpq    %r13, %r12
    jge     .Lphase2_done

    # Compute B_row = B + i*n*8
    movq    %r13, %rax
    imulq   %r12, %rax
    shlq    $3, %rax
    leaq    (%r8,%rax), %r14  # B_row

    # Load tmp[i] into scalar register
    movsd   (%r9,%r12,8), %xmm6    # tmp[i]
    mulsd   %xmm0, %xmm6           # alpha * tmp[i] (xmm0 = alpha)

    # Initialize B*x accumulator: ymm2 = 0.0
    vxorpd  %ymm2, %ymm2, %ymm2

    # Inner loop over columns
    xorq    %rbx, %rbx
    movq    %r10, %r15        # x pointer

    # Vectorized loop
    movq    %r13, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jl      .Lphase2_scalar

.Lphase2_vec:
    vmovupd (%r14,%rbx,8), %ymm3     # B[i][j..j+3]
    vmovupd (%r15,%rbx,8), %ymm4     # x[j..j+3]
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $4, %rbx
    movq    %r13, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jge     .Lphase2_vec

    # Reduce ymm2 to scalar in xmm7
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, %xmm7

.Lphase2_scalar:
    cmpq    %r13, %rbx
    jge     .Lphase2_final
.Lphase2_scalar_loop:
    movsd   (%r14,%rbx,8), %xmm3
    movsd   (%r15,%rbx,8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm7
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .Lphase2_scalar_loop

.Lphase2_final:
    # Now compute y[i] = alpha*tmp[i] + beta*(B*x)
    mulsd   %xmm1, %xmm7     # beta * Bx
    addsd   %xmm7, %xmm6     # alpha*tmp + beta*Bx
    movq    %r11, %rax       # y base
    movsd   %xmm6, (%rax,%r12,8)

    incq    %r12
    jmp     .Lphase2_outer

.Lphase2_done:

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size   gesummv, .-gesummv
