# void heat3d(long tsteps, long n, double *A, double *B)
# x86-64 Linux, System V, GNU assembler (AT&T syntax), AVX (256-bit).
#
# Layout: element (i,j,k) at index (i*n + j)*n + k.
# Every half-step is one of the two inner nestings; half-steps = 2*tsteps,
# source/destination base pointers swapped between half-steps.

    .text
    .globl  heat3d
    .type   heat3d, @function
    .p2align 4
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp            # stack slots

# Register map:
#   rdi = remaining half-steps          rdx = source base
#   rcx = destination base              rsi = n
#   r9  = 8*n  (j stride)               r15 = 8*n*n (i stride)
#   r8  = j offset (bytes)              [rsp+32] = i offset (bytes)
#   rax/rbx/rbp/r12/r13 = source lines (i,j), (i-1,j), (i+1,j), (i,j-1), (i,j+1)
#   r14 = destination line              r10 = k offset (bytes)
#   r11 = end offset for current k loop
#   Slots: [rsp]=iend, [rsp+8]=jend, [rsp+16]=vec end, [rsp+24]=scalar end

    movq    %rsi, %r9
    shlq    $3, %r9                  # r9 = 8*n
    movq    %r9, %r15
    imulq   %rsi, %r15               # r15 = 8*n*n

    leaq    -1(%rsi), %rax
    imulq   %r15, %rax
    movq    %rax, (%rsp)             # iend = 8*n*n*(n-1)

    leaq    -1(%rsi), %rax
    imulq   %r9, %rax
    movq    %rax, 8(%rsp)            # jend = 8*n*(n-1)

    leaq    -2(%rsi), %rax
    andq    $-4, %rax                # (n-2) & ~3  (vectorized element count)
    shlq    $3, %rax
    addq    $8, %rax
    movq    %rax, 16(%rsp)           # vec end = 8*(1 + ((n-2) & ~3))

    leaq    -1(%rsi), %rax
    shlq    $3, %rax
    movq    %rax, 24(%rsp)           # scalar end = 8*(n-1)

    leaq    (%rdi,%rdi), %rdi        # 2 * tsteps half-steps

    vbroadcastsd    .Lconst125(%rip), %ymm15

.Lhalf:
    movq    %r15, 32(%rsp)           # i offset = 8*n*n  (i = 1)
.Liloop:
    movq    %r9, %r8                 # j offset = 8*n    (j = 1)
.Ljloop:
    # source and destination line pointers for (i, j, 0)
    movq    %rdx, %rax
    addq    32(%rsp), %rax           # + i*8*n*n
    addq    %r8, %rax                # + j*8*n
    movq    %rcx, %r14
    addq    32(%rsp), %r14
    addq    %r8, %r14
    movq    %rax, %rbx
    subq    %r15, %rbx               # line (i-1, j)
    movq    %rax, %rbp
    addq    %r15, %rbp               # line (i+1, j)
    movq    %rax, %r12
    subq    %r9, %r12                # line (i, j-1)
    movq    %rax, %r13
    addq    %r9, %r13                # line (i, j+1)

    # ---- vector part over k: k = 1 .. ((n-2) & ~3), step 4 ----
    movq    16(%rsp), %r11
    movq    $8, %r10
.Lvloop:
    cmpq    %r11, %r10
    jae     .Lvdone
    vmovupd (%rax,%r10), %ymm2           # c = A[i][j][k..k+3]
    vaddpd  %ymm2, %ymm2, %ymm0          # 2c
    vmovupd (%rbp,%r10), %ymm1           # A[i+1][j][k..]
    vsubpd  %ymm0, %ymm1, %ymm1          # - 2c
    vaddpd  (%rbx,%r10), %ymm1, %ymm1    # + A[i-1][j][k..]
    vmulpd  %ymm15, %ymm1, %ymm1         # 0.125 * d_i
    vaddpd  %ymm2, %ymm2, %ymm0          # 2c
    vmovupd (%r13,%r10), %ymm3           # A[i][j+1][k..]
    vsubpd  %ymm0, %ymm3, %ymm3          # - 2c
    vaddpd  (%r12,%r10), %ymm3, %ymm3    # + A[i][j-1][k..]
    vmulpd  %ymm15, %ymm3, %ymm3         # 0.125 * d_j
    vaddpd  %ymm3, %ymm1, %ymm1          # 0.125*d_i + 0.125*d_j
    vaddpd  %ymm2, %ymm2, %ymm0          # 2c
    vmovupd 8(%rax,%r10), %ymm4          # A[i][j][k+1..]
    vsubpd  %ymm0, %ymm4, %ymm4          # - 2c
    vaddpd  -8(%rax,%r10), %ymm4, %ymm4  # + A[i][j][k-1..]
    vmulpd  %ymm15, %ymm4, %ymm4         # 0.125 * d_k
    vaddpd  %ymm4, %ymm1, %ymm1          # + 0.125*d_k
    vaddpd  %ymm2, %ymm1, %ymm1          # + c
    vmovupd %ymm1, (%r14,%r10)
    addq    $32, %r10
    jmp     .Lvloop
.Lvdone:

    # ---- scalar part over the remaining (n-2) & 3 elements ----
    movq    24(%rsp), %r11
.Lsloop:
    cmpq    %r11, %r10
    jae     .Lsdone
    vmovsd  (%rax,%r10), %xmm2           # c
    vaddsd  %xmm2, %xmm2, %xmm0          # 2c
    vmovsd  (%rbp,%r10), %xmm1           # A[i+1][j][k]
    vsubsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rbx,%r10), %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1         # 0.125 * d_i
    vaddsd  %xmm2, %xmm2, %xmm3          # 2c
    vmovsd  (%r13,%r10), %xmm0           # A[i][j+1][k]
    vsubsd  %xmm3, %xmm0, %xmm0
    vaddsd  (%r12,%r10), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0         # 0.125 * d_j
    vaddsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm2, %xmm3          # 2c
    vmovsd  8(%rax,%r10), %xmm4          # A[i][j][k+1]
    vsubsd  %xmm3, %xmm4, %xmm4
    vaddsd  -8(%rax,%r10), %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4         # 0.125 * d_k
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1          # + c
    vmovsd  %xmm1, (%r14,%r10)
    addq    $8, %r10
    jmp     .Lsloop
.Lsdone:

    addq    %r9, %r8                     # next j
    cmpq    8(%rsp), %r8
    jb      .Ljloop

    addq    %r15, 32(%rsp)               # next i
    movq    32(%rsp), %rax
    cmpq    (%rsp), %rax
    jb      .Liloop

    # swap source and destination bases for the next half-step
    movq    %rdx, %rax
    movq    %rcx, %rdx
    movq    %rax, %rcx
    decq    %rdi
    jne     .Lhalf

    vzeroupper
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
    .align 32
.Lconst125:
    .double 0.125
