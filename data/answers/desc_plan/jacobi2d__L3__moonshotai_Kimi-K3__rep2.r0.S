# jacobi2d.S — x86-64, GNU as, AT&T syntax, System V ABI
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each timestep:  pass 1 computes B interior from A,
#                 pass 2 computes A interior from B.
# Border rows/columns of both arrays are never written.

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------ loop-invariant setup ------
    movq    %rsi, %r8           # r8  = row stride in bytes = 8*n
    shlq    $3, %r8

    leaq    -2(%rsi), %r12      # r12 = n-2  (interior rows / interior cols)
    movq    %r12, %r13
    shrq    $2, %r13            # r13 = (n-2)>>2  (full 4-wide vectors per row)

    vbroadcastsd .LC0(%rip), %ymm15   # ymm15 = 0.2 in all 4 lanes

    # ------ timestep loop (tsteps >= 1, bottom-tested) ------
.Ltimestep:
    movq    %rdx, %r10          # r10 = src = A
    movq    %rcx, %r11          # r11 = dst = B

    # ------ half-step loop: exactly 2 passes per timestep ------
.Lhalfstep:
    # row pointers for i = 1
    movq    %r10, %r14          # r14 = north = src row 0
    leaq    (%r10,%r8), %r15    # r15 = mid   = src row 1
    leaq    (%r15,%r8), %rbx    # rbx = south = src row 2
    leaq    (%r11,%r8), %rbp    # rbp = dstrow = dst row 1
    movq    %r12, %r9           # r9  = interior row counter (n-2 >= 1)

.Lrow:
    movl    $8, %eax            # rax = byte offset of column j=1

    # --- vector loop over full 4-column groups ---
    movq    %r13, %rsi          # rsi = vector count = (n-2)>>2
    testq   %rsi, %rsi
    jz      .Lscalar_setup

.Lvec:
    vmovupd (%r15,%rax), %ymm0          # center
    vaddpd  -8(%r15,%rax), %ymm0, %ymm0 # west
    vaddpd  8(%r15,%rax), %ymm0, %ymm0  # east
    vaddpd  (%r14,%rax), %ymm0, %ymm0   # north
    vaddpd  (%rbx,%rax), %ymm0, %ymm0   # south
    vmulpd  %ymm15, %ymm0, %ymm0        # * 0.2
    vmovupd %ymm0, (%rbp,%rax)          # store dst[i][j..j+3]
    addq    $32, %rax
    decq    %rsi
    jnz     .Lvec

.Lscalar_setup:
    # --- scalar remainder loop: (n-2)&3 columns, rax carries over ---
    movq    %r12, %rsi
    andq    $3, %rsi
    jz      .Lrow_advance

.Lscalar:
    vmovsd  (%r15,%rax), %xmm0          # center
    vaddsd  -8(%r15,%rax), %xmm0, %xmm0 # west
    vaddsd  8(%r15,%rax), %xmm0, %xmm0  # east
    vaddsd  (%r14,%rax), %xmm0, %xmm0   # north
    vaddsd  (%rbx,%rax), %xmm0, %xmm0   # south
    vmulsd  %xmm15, %xmm0, %xmm0        # * 0.2
    vmovsd  %xmm0, (%rbp,%rax)          # store dst[i][j]
    addq    $8, %rax
    decq    %rsi
    jnz     .Lscalar

.Lrow_advance:
    movq    %r15, %r14          # north <- mid
    movq    %rbx, %r15          # mid   <- south
    addq    %r8, %rbx           # south += stride
    addq    %r8, %rbp           # dstrow += stride
    decq    %r9
    jnz     .Lrow

    # end of half-step: swap src/dst, repeat once (while src != A)
    xchgq   %r10, %r11
    cmpq    %rdx, %r10
    jne     .Lhalfstep

    # end of timestep
    decq    %rdi
    jnz     .Ltimestep

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC0:
    .double 0.2                 # 0x3FC999999999999A, same value as C literal

    .section .note.GNU-stack,"",@progbits
