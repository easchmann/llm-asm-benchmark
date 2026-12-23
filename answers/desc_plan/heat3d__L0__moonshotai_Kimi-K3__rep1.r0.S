# heat3d.S
#
# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each timestep is two identical 7-point-stencil passes with the roles of
# A and B exchanged, so the stencil loop nest runs 2*tsteps times with the
# source/destination pointers swapped after every pass:
#     dst[i][j][k] = 0.125*(sum of the six face neighbors) + 0.25*center
# (algebraically identical to the C expression; the three -2*center terms
# combine with the final +center).
#
# Register allocation (after prologue):
#   r12 = n                r13 = source base      r14 = destination base
#   rbx = 8*n*n (plane)    r15 = half-passes left = 2*tsteps
#   rbp = i                rcx = j countdown      rax = k-1 (k loops) / scratch
#   rdx = 8*n (row stride) outside k loops; inside k loops it holds the
#         vector bound m4, then the scalar bound m, then is recomputed.
#   r10 = &src[i][j][0]    rsi = &src[i][j-1][0]  rdi = &src[i][j+1][0]
#   r8  = &src[i-1][j][0]  r9  = &src[i+1][j][0]  r11 = &dst[i][j][0]
#   ymm14 = 0.125 (broadcast), ymm15 = 0.25 (broadcast)
#
# Uses only VEX-encoded AVX/SSE2-class instructions; no calls are made.

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r12              # r12 = n
    movq    %rdx, %r13              # source      = A
    movq    %rcx, %r14              # destination = B
    imulq   %rsi, %rsi              # n*n
    leaq    0(,%rsi,8), %rbx        # rbx = 8*n*n plane stride (bytes)
    leaq    (%rdi,%rdi), %r15       # r15 = 2*tsteps half-passes

    vbroadcastsd .Lc125(%rip), %ymm14   # 0.125
    vbroadcastsd .Lc25(%rip), %ymm15    # 0.25

    testq   %r15, %r15
    jle     .Ldone                  # tsteps == 0 (defensive): no-op
    leaq    -2(%r12), %rax          # m = n-2 = interior extent
    testq   %rax, %rax
    jle     .Ldone                  # n <= 2 (defensive): interior empty

# ---------------- one half-pass: dst = stencil(src) ----------------
.Lpass:
    movl    $1, %ebp                # i = 1
.Li:
    leaq    -2(%r12), %rax          # m = n-2
    cmpq    %rax, %rbp
    jg      .Lpassdone              # i > n-2: pass finished

    # Build the six row pointers for (i, j = 1).
    movq    %rbp, %r10
    imulq   %rbx, %r10              # i * 8*n*n
    leaq    0(,%r12,8), %rdx        # rdx = 8*n row stride
    addq    %r13, %r10
    addq    %rdx, %r10              # r10 = &src[i][1][0]
    movq    %r10, %rsi
    subq    %rdx, %rsi              # rsi = &src[i][0][0]   (j-1)
    leaq    (%r10,%rdx), %rdi       # rdi = &src[i][2][0]   (j+1)
    movq    %r10, %r8
    subq    %rbx, %r8               # r8  = &src[i-1][1][0]
    leaq    (%r10,%rbx), %r9        # r9  = &src[i+1][1][0]
    movq    %r14, %r11
    subq    %r13, %r11
    addq    %r10, %r11              # r11 = &dst[i][1][0]
    movq    %rax, %rcx              # j countdown = m

# ---------------- one j row ----------------
.Lj:
    xorl    %eax, %eax              # rax = k-1 = 0
    leaq    -2(%r12), %rdx
    andq    $-4, %rdx               # rdx = m4 = (n-2) & ~3  (vector bound)
    cmpq    %rdx, %rax
    jge     .Ltail

    .align 16
.Lvec:                              # 4 doubles per iteration, k = rax+1
    vmovupd  8(%r10,%rax,8), %ymm0  # center   src[i][j][k..k+3]
    vmovupd  0(%r10,%rax,8), %ymm1  # k-1
    vmovupd 16(%r10,%rax,8), %ymm2  # k+1
    vmovupd  8(%rsi,%rax,8), %ymm3  # j-1
    vmovupd  8(%rdi,%rax,8), %ymm4  # j+1
    vmovupd  8(%r8 ,%rax,8), %ymm5  # i-1
    vmovupd  8(%r9 ,%rax,8), %ymm6  # i+1
    vaddpd   %ymm1, %ymm2, %ymm7
    vaddpd   %ymm3, %ymm7, %ymm7
    vaddpd   %ymm4, %ymm7, %ymm7
    vaddpd   %ymm5, %ymm7, %ymm7
    vaddpd   %ymm6, %ymm7, %ymm7    # sum of the six neighbors
    vmulpd   %ymm14, %ymm7, %ymm7   # 0.125 * sum6
    vmulpd   %ymm15, %ymm0, %ymm0   # 0.25 * center
    vaddpd   %ymm0, %ymm7, %ymm7
    vmovupd  %ymm7, 8(%r11,%rax,8)  # dst[i][j][k..k+3]
    addq     $4, %rax
    cmpq     %rdx, %rax
    jl       .Lvec

.Ltail:                             # remaining m % 4 elements
    leaq    -2(%r12), %rdx          # rdx = m (scalar bound)
    cmpq    %rdx, %rax
    jge     .Lrownext
.Lscal:
    vmovsd   8(%r10,%rax,8), %xmm0
    vmovsd   0(%r10,%rax,8), %xmm1
    vmovsd  16(%r10,%rax,8), %xmm2
    vmovsd   8(%rsi,%rax,8), %xmm3
    vmovsd   8(%rdi,%rax,8), %xmm4
    vmovsd   8(%r8 ,%rax,8), %xmm5
    vmovsd   8(%r9 ,%rax,8), %xmm6
    vaddsd   %xmm1, %xmm2, %xmm7
    vaddsd   %xmm3, %xmm7, %xmm7
    vaddsd   %xmm4, %xmm7, %xmm7
    vaddsd   %xmm5, %xmm7, %xmm7
    vaddsd   %xmm6, %xmm7, %xmm7
    vmulsd   %xmm14, %xmm7, %xmm7
    vmulsd   %xmm15, %xmm0, %xmm0
    vaddsd   %xmm0, %xmm7, %xmm7
    vmovsd   %xmm7, 8(%r11,%rax,8)
    addq     $1, %rax
    cmpq     %rdx, %rax
    jl       .Lscal

.Lrownext:                          # advance all six row pointers by 8*n
    leaq    0(,%r12,8), %rdx
    addq    %rdx, %r10
    addq    %rdx, %rsi
    addq    %rdx, %rdi
    addq    %rdx, %r8
    addq    %rdx, %r9
    addq    %rdx, %r11
    decq    %rcx                    # next j
    jne     .Lj

    incq    %rbp                    # next i
    jmp     .Li

.Lpassdone:
    movq    %r13, %rax              # swap source <-> destination
    movq    %r14, %r13
    movq    %rax, %r14
    decq    %r15
    jne     .Lpass

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc125:
    .double 0.125
.Lc25:
    .double 0.25

    .section .note.GNU-stack,"",@progbits
