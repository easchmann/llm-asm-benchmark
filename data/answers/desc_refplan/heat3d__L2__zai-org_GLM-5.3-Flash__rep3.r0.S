# void heat3d(long tsteps, long n, double *A, double *B)
#
# Explicit 3-D heat stencil.  Each full step consists of two half-steps:
#   half-step 1: B_interior = A + 0.125*(D_i A + D_j A + D_k A)
#   half-step 2: A_interior = B + 0.125*(D_i B + D_j B + D_k B)
# Boundary elements (any index equal to 0 or n-1) are never written.
#
# GNU assembler, AT&T syntax, System V ABI, AVX (256-bit) only.

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    # Entry state:  rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = 2*tsteps half-steps
    addq    %rdi, %rdi

    # r15 = 8*n*n : byte stride between consecutive i-planes
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    # ymm15 = 0.125 broadcast (0.125 = 0x3FC0000000000000 as a double)
    movabsq $0x3FC0000000000000, %rax
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

    # rdx = source array, rcx = destination array (swapped every half-step)
.Lhalf_loop:
    leaq    -2(%rsi), %r8           # r8 = i = n-2 (counts down to 1)

.Li_loop:
    leaq    -2(%rsi), %r9           # r9 = j = n-2 (counts down to 1)

.Lj_loop:
    # ---- compute the six line pointers for this (i, j) -------------------
    movq    %r8, %rax
    imulq   %rsi, %rax              # i*n
    addq    %r9, %rax               # i*n + j
    imulq   %rsi, %rax              # (i*n + j)*n elements
    leaq    (%rcx,%rax,8), %r14     # destination line (i, j, 0)
    leaq    (%rdx,%rax,8), %rax     # source line (i, j, 0); rax = centre line
    leaq    (%rax,%r15), %rbp       # rbp = line (i+1, j)
    movq    %rax, %rbx
    subq    %r15, %rbx              # rbx = line (i-1, j)
    leaq    (%rax,%rsi,8), %r13     # r13 = line (i, j+1)
    movq    %rsi, %r10
    shlq    $3, %r10                # 8*n
    negq    %r10
    leaq    (%rax,%r10), %r12       # r12 = line (i, j-1)

    # ---- vector part over k: k = 1, 5, 9, ... while k < limit ------------
    movq    $1, %r10                # r10 = k
    leaq    -2(%rsi), %r11          # n - 2
    andq    $-4, %r11               # 4 * floor((n-2)/4)
    incq    %r11                    # vector limit = 1 + ((n-2) & -4)
.Lvector_loop:
    cmpq    %r11, %r10
    jae     .Lscalar_setup

    vmovupd (%rax,%r10,8), %ymm0    # c    = A[i][j][k..k+3]
    vaddpd  %ymm0, %ymm0, %ymm1     # 2c
    vmovupd (%rbp,%r10,8), %ymm2    # A[i+1][j][k..]
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2     # d_i
    vmovupd (%r13,%r10,8), %ymm3    # A[i][j+1][k..]
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r12,%r10,8), %ymm3, %ymm3     # d_j
    vmovupd 8(%rax,%r10,8), %ymm4   # A[i][j][k+1 ..]
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax,%r10,8), %ymm4, %ymm4   # d_k
    vaddpd  %ymm3, %ymm2, %ymm2     # d_i + d_j
    vaddpd  %ymm4, %ymm2, %ymm2     # + d_k
    vmulpd  %ymm15, %ymm2, %ymm2    # * 0.125
    vaddpd  %ymm0, %ymm2, %ymm2     # + c
    vmovupd %ymm2, (%r14,%r10,8)
    addq    $4, %r10
    jmp     .Lvector_loop

    # ---- scalar part over k: remaining elements up to k = n-2 ------------
.Lscalar_setup:
    leaq    -1(%rsi), %r11          # scalar limit = n - 1
.Lscalar_loop:
    cmpq    %r11, %r10
    jae     .Lk_done

    vmovsd  (%rax,%r10,8), %xmm0    # c    = A[i][j][k]
    vaddsd  %xmm0, %xmm0, %xmm1     # 2c
    vmovsd  (%rbp,%r10,8), %xmm2    # A[i+1][j][k]
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx,%r10,8), %xmm2, %xmm2     # d_i
    vmovsd  (%r13,%r10,8), %xmm3    # A[i][j+1][k]
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r12,%r10,8), %xmm3, %xmm3     # d_j
    vmovsd  8(%rax,%r10,8), %xmm4   # A[i][j][k+1]
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax,%r10,8), %xmm4, %xmm4   # d_k
    vaddsd  %xmm3, %xmm2, %xmm2     # d_i + d_j
    vaddsd  %xmm4, %xmm2, %xmm2     # + d_k
    vmulsd  %xmm15, %xmm2, %xmm2    # * 0.125
    vaddsd  %xmm0, %xmm2, %xmm2     # + c
    vmovsd  %xmm2, (%r14,%r10,8)
    incq    %r10
    jmp     .Lscalar_loop

    # ---- end of one (i, j) line ------------------------------------------
.Lk_done:
    decq    %r9
    jnz     .Lj_loop
    decq    %r8
    jnz     .Li_loop

    # one half-step finished: swap source and destination
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, .-heat3d
