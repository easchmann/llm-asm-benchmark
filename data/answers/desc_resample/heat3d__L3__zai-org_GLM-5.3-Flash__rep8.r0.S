# heat3d - 3D heat equation stencil, x86-64, GNU assembler, AT&T syntax
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Element (i,j,k) is at index (i*n + j)*n + k.
# Per half step:  dst[i,j,k] = 0.25*src[i,j,k]
#                             + 0.125*( src[i-1,j,k] + src[i+1,j,k]
#                                     + src[i,j-1,k] + src[i,j+1,k]
#                                     + src[i,j,k-1] + src[i,j,k+1] )
# (identical to src + 0.125*(sum of second differences on the 3 axes)).
# Each time step applies this A->B, then B->A. Boundaries untouched.
# The vectorized math uses: result = 0.25*c + 0.125*(sum of 6 neighbours),
# which expands to exactly the expression above.

    .text
    .globl  heat3d
    .type   heat3d, @function

    .section .rodata
    .align 32
.Lc125: .double 0.125, 0.125, 0.125, 0.125
.Lc25:  .double 0.25, 0.25, 0.25, 0.25

    .text
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12          # r12 = tsteps
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

.Ltime_step:
    # half step: B <- stencil(A)
    movq    %r14, %rdi          # src = A
    movq    %r15, %rsi          # dst = B
    movq    %r13, %rdx          # n
    call    .Lsweep
    # half step: A <- stencil(B)
    movq    %r15, %rdi          # src = B
    movq    %r14, %rsi          # dst = A
    movq    %r13, %rdx          # n
    call    .Lsweep

    decq    %r12
    jnz     .Ltime_step

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, . - heat3d

#
# Internal one-directional sweep (not an external function):
#   rdi = src array, rsi = dst array, rdx = n
# dst interior = stencil(src); all rows are processed with a pointer
# set that walks (i,j) while the k axis is handled by aligned-in-value
# unaligned 4-wide AVX vectors plus a scalar remainder.
#
.Lsweep:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r11          # r11 = n
    movq    %rdi, %rax          # rax = src
    leaq    -2(%rdx), %rdx      # rdx = n-2 (limit: i,j,k run 1..n-2)
    movq    %rsi, %r12          # r12 = dst (temporary holder)

    movq    %r11, %rsi
    imulq   %r11, %rsi          # n*n
    shlq    $3, %rsi            # n^2 * 8 bytes (row i -> row i+1 stride)
    movq    %rsi, %r15          # r15 = i-stride in bytes

    movq    %r11, %rdi
    shlq    $3, %rdi            # rdi = n*8 bytes (row j -> row j+1 stride)

    addq    %r15, %rsi          # offset of (i=1, j=1) row start
    leaq    (%rax,%rsi), %r8    # r8  = src row (i=1, j=1)   [center]
    addq    %rsi, %r12          # r12 = dst row (i=1, j=1)
    leaq    (%r8,%r15), %r9     # r9  = src row (i+1, j)      [i+1 neighbour]
    movq    %r8, %r10
    subq    %r15, %r10          # r10 = src row (i-1, j)      [i-1 neighbour]

    vmovapd .Lc125(%rip), %ymm14    # 0.125 x 4
    vmovapd .Lc25(%rip),  %ymm15    # 0.25  x 4

    movq    %rdx, %rbp          # i loop iterations (n-2)
.Li_loop:
    movq    %rdx, %rbx          # j loop iterations (n-2)
.Lj_loop:
    leaq    (%r8,%rdi), %r14    # r14 = src row (i, j+1)
    movq    %r8, %r13
    subq    %rdi, %r13          # r13 = src row (i, j-1)

    leaq    -3(%rdx), %rsi      # vector limit: k <= (n-2)-3
    movq    $1, %rcx            # k = 1 (interior start)
    cmpq    %rsi, %rcx
    jg      .Lscalar

.Lvec:
    # sum of the 6 neighbours
    vmovupd  (%r9,%rcx,8), %ymm7            # A[i+1,j,k..k+3]
    vaddpd   (%r10,%rcx,8), %ymm7, %ymm7    # + A[i-1,j,k..k+3]
    vaddpd   (%r14,%rcx,8), %ymm7, %ymm7    # + A[i,j+1,k..k+3]
    vaddpd   (%r13,%rcx,8), %ymm7, %ymm7    # + A[i,j-1,k..k+3]
    vaddpd   -8(%r8,%rcx,8), %ymm7, %ymm7   # + A[i,j,k-1 .. k+2]
    vaddpd   8(%r8,%rcx,8), %ymm7, %ymm7    # + A[i,j,k+1 .. k+4]
    vmulpd   %ymm14, %ymm7, %ymm7           # * 0.125
    vmulpd   (%r8,%rcx,8), %ymm15, %ymm8    # 0.25 * A[i,j,k..k+3]
    vaddpd   %ymm8, %ymm7, %ymm7
    vmovupd  %ymm7, (%r12,%rcx,8)

    addq    $4, %rcx
    cmpq    %rsi, %rcx
    jle     .Lvec

.Lscalar:
    cmpq    %rdx, %rcx
    jg      .Lrow_done
.Lsc_loop:
    vmovsd   (%r9,%rcx,8), %xmm7
    vaddsd   (%r10,%rcx,8), %xmm7, %xmm7
    vaddsd   (%r14,%rcx,8), %xmm7, %xmm7
    vaddsd   (%r13,%rcx,8), %xmm7, %xmm7
    vaddsd   -8(%r8,%rcx,8), %xmm7, %xmm7
    vaddsd   8(%r8,%rcx,8), %xmm7, %xmm7
    vmulsd   %xmm14, %xmm7, %xmm7
    vmulsd   (%r8,%rcx,8), %xmm15, %xmm8
    vaddsd   %xmm8, %xmm7, %xmm7
    vmovsd   %xmm7, (%r12,%rcx,8)

    incq    %rcx
    cmpq    %rdx, %rcx
    jle     .Lsc_loop

.Lrow_done:
    # advance all four row pointers to j+1
    addq    %rdi, %r8
    addq    %rdi, %r9
    addq    %rdi, %r10
    addq    %rdi, %r12
    decq    %rbx
    jnz     .Lj_loop

    # step back (n-2) j-advances: back to (i, j=1)
    movq    %r15, %rax
    subq    %rdi, %rax
    subq    %rdi, %rax          # rax = (n-2)*n*8 bytes
    subq    %rax, %r8
    subq    %rax, %r9
    subq    %rax, %r10
    subq    %rax, %r12
    # advance to next i
    addq    %r15, %r8
    addq    %r15, %r9
    addq    %r15, %r10
    addq    %r15, %r12
    decq    %rbp
    jnz     .Li_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
