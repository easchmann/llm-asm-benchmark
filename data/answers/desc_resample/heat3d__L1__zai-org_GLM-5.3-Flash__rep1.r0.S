# ---------------------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)
#
# 5-point-per-axis (7-point) 3D heat stencil, two sweeps per time step.
#   B[.][.][.] = 0.25*A[...] + 0.125*(sum of 6 neighbours of A)
#   A[.][.][.] = same expression with A and B swapped
#
# Index (i,j,k) -> ((i*n + j)*n + k), interior 1 <= i,j,k <= n-2.
# Vectorized with AVX (4 doubles / iteration) over the k axis, with a
# scalar (SSE2-compatible, VEX-encoded) remainder loop.
#
# GNU assembler, AT&T syntax, x86-64 System V, no external calls.
# ---------------------------------------------------------------------------

    .section .rodata
    .align 8
.Lconst125:
    .double 0.125
.Lconst025:
    .double 0.25

    .text

# ---------------------------------------------------------------------------
# SWEEP src, dst : dst[1..n-2][1..n-2][1..n-2] <- stencil(src)
#
# Register conventions inside the sweep:
#   %rbp  = n                 (persistent)
#   %r12  = n*8   (byte stride between consecutive j rows)
#   %r13  = n*n*8 (byte stride between consecutive i planes)
#   \src  = base of source array   (r14 or r15)
#   \dst  = base of destination array (the other one)
#   %rax  = &src[i][j][k]        (current center element)
#   %rdx  = &src[i-1][j-1][k]    (always rax - r13 - r12)
#   %r11  = &dst[i][j][k]
#   %r8   = i loop counter (n-2)
#   %r9   = j loop counter (n-2)
#   %rcx  = vector iteration count ((n-2) / 4)
#   %rsi  = scalar tail count     ((n-2) % 4)
#   %ymm14 = broadcast 0.125    %ymm15 = broadcast 0.25
# ---------------------------------------------------------------------------
    .macro SWEEP src, dst
    # rax = &src[1][1][1]
    mov  \src, %rax
    add  %r12, %rax
    add  %r13, %rax
    add  $8, %rax
    # r11 = &dst[1][1][1]
    mov  \dst, %r11
    add  %r12, %r11
    add  %r13, %r11
    add  $8, %r11
    # rdx = rax - plane stride - row stride
    mov  %rax, %rdx
    sub  %r13, %rdx
    sub  %r12, %rdx

    mov  %rbp, %r8
    sub  $2, %r8                    # number of i rows = n-2
.Li_\@:
    mov  %rbp, %r9
    sub  $2, %r9                    # number of j rows = n-2
.Lj_\@:
    # inner loop over k:  m = n-2 elements
    mov  %rbp, %rcx
    sub  $2, %rcx
    shr  $2, %rcx                   # full 4-lane vector iterations
    mov  %rbp, %rsi
    sub  $2, %rsi
    and  $3, %rsi                   # scalar tail elements

    test %rcx, %rcx
    jz   .Ltail_\@
.Lvec_\@:
    vmovupd    (%rax), %ymm0        # center  k..k+3
    vmovupd    8(%rax), %ymm1       # A[k+1..k+4]  (k+1 neighbour)
    vmovupd   -8(%rax), %ymm2       # A[k-1..k+2]  (k-1 neighbour)
    vaddpd     %ymm2, %ymm1, %ymm1
    vmovupd    (%rax,%r13), %ymm2   # i+1 plane
    vaddpd     %ymm2, %ymm1, %ymm1
    vmovupd    (%rax,%r12), %ymm2   # j+1 row
    vaddpd     %ymm2, %ymm1, %ymm1
    vmovupd    (%rdx,%r12), %ymm2   # i-1 plane   (rax - r13 - r12 + r12)
    vaddpd     %ymm2, %ymm1, %ymm1
    vmovupd    (%rdx,%r13), %ymm2   # j-1 row     (rax - r13 - r12 + r13)
    vaddpd     %ymm2, %ymm1, %ymm1
    vmulpd     %ymm14, %ymm1, %ymm1 # 0.125 * (sum of 6 neighbours)
    vmulpd     %ymm15, %ymm0, %ymm0 # 0.25 * center
    vaddpd     %ymm0, %ymm1, %ymm0
    vmovupd    %ymm0, (%r11)
    add  $32, %rax
    add  $32, %rdx
    add  $32, %r11
    dec  %rcx
    jnz  .Lvec_\@

.Ltail_\@:
    test %rsi, %rsi
    jz   .Ljnext_\@
.Lst_\@:
    vmovsd     (%rax), %xmm0        # center
    vmovsd     8(%rax), %xmm1       # k+1
    vmovsd    -8(%rax), %xmm2       # k-1
    vaddsd     %xmm2, %xmm1, %xmm1
    vmovsd     (%rax,%r13), %xmm3   # i+1
    vaddsd     %xmm3, %xmm1, %xmm1
    vmovsd     (%rax,%r12), %xmm3   # j+1
    vaddsd     %xmm3, %xmm1, %xmm1
    vmovsd     (%rdx,%r12), %xmm3   # i-1
    vaddsd     %xmm3, %xmm1, %xmm1
    vmovsd     (%rdx,%r13), %xmm3   # j-1
    vaddsd     %xmm3, %xmm1, %xmm1
    vmulsd     %xmm14, %xmm1, %xmm1 # 0.125 * sum(neighbours)
    vmulsd     %xmm15, %xmm0, %xmm0 # 0.25 * center
    vaddsd     %xmm0, %xmm1, %xmm0
    vmovsd     %xmm0, (%r11)
    add  $8, %rax
    add  $8, %rdx
    add  $8, %r11
    dec  %rsi
    jnz  .Lst_\@

.Ljnext_\@:
    # after the k loops rax/r11 point at k = n-1; moving to (i, j+1, 1)
    # is +2 doubles = +16 bytes.
    add  $16, %rax
    add  $16, %rdx
    add  $16, %r11
    dec  %r9
    jnz  .Lj_\@

    # after the j loop rax points at (i, n-1, 1); moving to (i+1, 1, 1)
    # is +2n doubles = +2 * r12 bytes.
    add  %r12, %rax
    add  %r12, %rax
    add  %r12, %rdx
    add  %r12, %rdx
    add  %r12, %r11
    add  %r12, %r11
    dec  %r8
    jnz  .Li_\@
    .endm

# ---------------------------------------------------------------------------
    .globl heat3d
    .type  heat3d, @function
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov  %rdi, %rbx                 # tsteps counter
    mov  %rsi, %rbp                 # n
    mov  %rsi, %r12
    shl  $3, %r12                   # r12 = n*8      (j row stride, bytes)
    mov  %rsi, %r13
    imul %rsi, %r13
    shl  $3, %r13                   # r13 = n*n*8    (i plane stride, bytes)
    mov  %rdx, %r14                 # A
    mov  %rcx, %r15                 # B

    # constants: ymm14 = 0.125, ymm15 = 0.25 (low xmm lanes used by scalar tail)
    vbroadcastsd .Lconst125(%rip), %ymm14
    vbroadcastsd .Lconst025(%rip), %ymm15

.Ltime_step:
    SWEEP %r14, %r15                # B <- stencil(A)
    SWEEP %r15, %r14                # A <- stencil(B)
    dec  %rbx
    jnz  .Ltime_step

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size heat3d, .-heat3d
