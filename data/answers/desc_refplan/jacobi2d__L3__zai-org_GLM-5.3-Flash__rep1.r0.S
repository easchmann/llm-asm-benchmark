#jacobi2d: 5-point Jacobi stencil, tsteps sweeps over an n x n matrix,
#          alternating between A and B; borders are left untouched.
#          GNU assembler, AT&T syntax, System V ABI, Linux x86-64.
#          Uses AVX (256-bit), no AVX-512, no external calls.

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# Register usage (System V):
#   %rdi - tsteps on entry, then 2*tsteps half-step counter
#   %rsi - n (row/column count), n >= 3
#   %rdx - source matrix of current half-step (A on entry)
#   %rcx - destination matrix of current half-step (B on entry)
#   %rbx - source row i-1   (callee-saved)
#   %r10 - source row i
#   %r12 - source row i+1   (callee-saved)
#   %r11 - destination row i
#   %r8  - row index i (1 .. n-2)
#   %r9  - column index j
#   %rax - end of the vector part: 1 + ((n-2) & ~3)
#   %r13 - row stride in bytes = 8*n   (callee-saved)
#   %r14 - n-1                          (callee-saved)
#   %ymm15 - broadcast 0.2
#   %ymm0, %ymm1, %ymm2 - temporaries

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rsi, %r13
    salq    $3, %r13            # %r13 = 8*n (row stride in bytes)
    leaq    -1(%rsi), %r14      # %r14 = n-1
    addq    %rdi, %rdi          # 2*tsteps half-steps (A->B, then B->A)

    vbroadcastsd .LC0(%rip), %ymm15   # ymm15 = {0.2, 0.2, 0.2, 0.2}

.Lhalf:
    # Row pointers for row i = 1: source base + 8*n, neighbours -/+ 8*n,
    # destination base + 8*n.
    leaq    (%rdx,%r13), %r10   # source row 1
    movq    %rdx, %rbx          # source row 0
    leaq    (%rdx,%r13,2), %r12 # source row 2
    leaq    (%rcx,%r13), %r11   # destination row 1

    movq    $1, %r8             # i = 1

.Lrow:
    movq    $1, %r9             # j = 1

    # Vector part end: 1 + ((n-2) & ~3)
    leaq    -1(%r14), %rax      # n-2
    andq    $-4, %rax
    incq    %rax

.Lvec:
    cmpq    %rax, %r9
    jae     .Lscal

    vmovupd (%r10,%r9,8), %ymm0        # centre  A[i,j .. j+3]
    vmovupd -8(%r10,%r9,8), %ymm1      # left    A[i,j-1 .. j+2]
    vmovupd 8(%r10,%r9,8), %ymm2       # right   A[i,j+1 .. j+4]
    vaddpd  %ymm1, %ymm0, %ymm0        # + left
    vaddpd  %ymm2, %ymm0, %ymm0        # + right
    vmovupd (%rbx,%r9,8), %ymm1        # up      A[i-1,j .. j+3]
    vaddpd  %ymm1, %ymm0, %ymm0        # + up
    vmovupd (%r12,%r9,8), %ymm1        # down    A[i+1,j .. j+3]
    vaddpd  %ymm1, %ymm0, %ymm0        # + down
    vmulpd  %ymm15, %ymm0, %ymm0       # * 0.2
    vmovupd %ymm0, (%r11,%r9,8)        # store to destination row i

    addq    $4, %r9
    jmp     .Lvec

.Lscal:
    cmpq    %r14, %r9           # while j < n-1
    jae     .Lrowdone

    vmovsd  (%r10,%r9,8), %xmm0        # centre
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0   # + left
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0    # + right
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0     # + up
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0     # + down
    vmulsd  %xmm15, %xmm0, %xmm0           # * 0.2
    vmovsd  %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp     .Lscal

.Lrowdone:
    addq    %r13, %r10
    addq    %r13, %rbx
    addq    %r13, %r12
    addq    %r13, %r11
    incq    %r8
    cmpq    %r14, %r8           # while i < n-1
    jb      .Lrow

    # Swap source and destination for the next half-step.
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2                 # scale factor 1/5
