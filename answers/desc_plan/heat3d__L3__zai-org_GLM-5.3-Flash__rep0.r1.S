# =============================================================================
# heat3d(long tsteps, long n, double *A, double *B)
#
# Repeats tsteps times:
#   B(i,j,k) = A(i,j,k) + 0.125 * (second difference of A along k, j and i)
#   then the same from B back into A.
# Only interior points 1..n-2 are written; boundaries of both arrays stay fixed.
#
# Layout: element (i,j,k) at byte offset ((i*n + j)*n + k) * 8.
#
# GNU as, AT&T syntax, SysV x86-64, AVX/AVX2 (no AVX-512, no calls).
#
# Register use:
#   rbx = in array base   rbp = out array base   (swapped between half steps)
#   rsi = s1 = 8n (row stride)      rdi = s2 = 8*n*n (plane stride)
#   r13 = remaining half steps      r14 = i counter   r15 = rows left in plane
#   r12 = temp (i*s2 / scalar-loop bound)
#   r8  = center row ptr (+8)   r9 = row j-1 (+8)   r10 = row j+1 (+8)
#   rax = row i-1 (+8)          rcx = row i+1 (+8)  r11 = out row (+8)
#   rdx = k-loop byte offset (counts down)
#   ymm14 = 6.0, ymm15 = 0.125 (kept live across the whole function)
#
# All row pointers are pre-advanced by +8 so that element k is at
# [ptr + 8*(k-1)]; km/kp use -8/+8 displacements.  The vector loop walks
# chunks in descending offset order so a sign flag ends the loop.
# =============================================================================

    .text
    .globl  heat3d
    .type   heat3d, @function
    .p2align 5
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %rbx              # in  = A (first half step A -> B)
    movq    %rcx, %rbp              # out = B
    leaq    (%rdi,%rdi), %r13       # 2*tsteps half steps
    shlq    $3, %rsi                # s1 = 8*n
    movq    %rsi, %rdi
    shrq    $3, %rdi                # n
    imulq   %rsi, %rdi              # s2 = 8*n*n

    vbroadcastsd .LC6(%rip), %ymm14     # all lanes = 6.0
    vbroadcastsd .LC125(%rip), %ymm15   # all lanes = 0.125

    testq   %r13, %r13
    je      .Ldone

.Lsweep:
    movq    $1, %r14                # i = 1

.Lplane:
    # --- plane pointers (i = current plane) -----------------------------------
    movq    %r14, %r12
    imulq   %rdi, %r12              # r12 = i * s2
    leaq    (%rbx,%r12), %r8        # planeIn
    leaq    8(%rbx,%r12), %r9       # row j-1  (j=1 -> row 0), +8
    leaq    8(%r8,%rsi,2), %r10     # row j+1  (j=1 -> row 2), +8
    leaq    8(%r8,%rsi), %r8        # center row (j=1), +8
    movq    %r8, %rax
    subq    %rdi, %rax              # row i-1, +8
    leaq    (%r8,%rdi), %rcx        # row i+1, +8
    leaq    8(%rbp,%r12), %r11      # out row (j=1)
    addq    %rsi, %r11

    # --- row loop counter: ni = n - 2 -----------------------------------------
    movq    %rsi, %r15
    shrq    $3, %r15
    subq    $2, %r15

.Lrow:
    # --- Vectorized part: nv = (n-2) >> 2 chunks of 4 doubles -----------------
    movq    %rsi, %rdx
    subq    $16, %rdx               # (n-2)*8 bytes of interior
    andq    $-32, %rdx              # 32*nv
    subq    $32, %rdx               # rdx = 32*(nv-1); negative -> no vectors
    js      .Lscalsetup
.Lvloop:
    vmovupd (%r8,%rdx), %ymm0       # c
    vmovupd -8(%r8,%rdx), %ymm1     # c[k-1]
    vmovupd 8(%r8,%rdx), %ymm2      # c[k+1]
    vaddpd  %ymm1, %ymm2, %ymm7     # km + kp
    vmovupd (%rax,%rdx), %ymm3      # up
    vaddpd  %ymm3, %ymm7, %ymm7
    vmovupd (%rcx,%rdx), %ymm4      # dn
    vaddpd  %ymm4, %ymm7, %ymm7
    vmovupd (%r9,%rdx), %ymm5       # jm
    vaddpd  %ymm5, %ymm7, %ymm7
    vmovupd (%r10,%rdx), %ymm6      # jp
    vaddpd  %ymm6, %ymm7, %ymm7     # s = sum of 6 neighbours
    vmulpd  %ymm14, %ymm0, %ymm8    # 6c
    vsubpd  %ymm8, %ymm7, %ymm7     # s - 6c
    vmulpd  %ymm15, %ymm7, %ymm7    # 0.125 * (s - 6c)
    vaddpd  %ymm0, %ymm7, %ymm7     # c + ...
    vmovupd %ymm7, (%r11,%rdx)
    subq    $32, %rdx
    jns     .Lvloop

    # --- Scalar tail: 0..3 doubles (also covers nv == 0 rows) -----------------
    # Scalar offsets run from q' = s1 - 24 (element k = n-2) down to
    # q' = 32*nv (element k = 4*nv + 1), inclusive, step -8.
.Lscalsetup:
    movq    %rsi, %r12
    subq    $16, %r12
    andq    $-32, %r12              # lower bound = 32*nv
    leaq    -24(%rsi), %rdx         # start q' = s1 - 24
    cmpq    %r12, %rdx
    jb      .Lrowadv                # no scalar elements left
.Lscal:
    vmovsd  (%r8,%rdx), %xmm0       # c
    vmovsd  -8(%r8,%rdx), %xmm1     # k-1
    vmovsd  8(%r8,%rdx), %xmm2      # k+1
    vaddsd  %xmm1, %xmm2, %xmm7
    vmovsd  (%rax,%rdx), %xmm3
    vaddsd  %xmm3, %xmm7, %xmm7
    vmovsd  (%rcx,%rdx), %xmm4
    vaddsd  %xmm4, %xmm7, %xmm7
    vmovsd  (%r9,%rdx), %xmm5
    vaddsd  %xmm5, %xmm7, %xmm7
    vmovsd  (%r10,%rdx), %xmm6
    vaddsd  %xmm6, %xmm7, %xmm7
    vmulsd  %xmm14, %xmm0, %xmm8    # 6c
    vsubsd  %xmm8, %xmm7, %xmm7     # s - 6c
    vmulsd  %xmm15, %xmm7, %xmm7    # 0.125 * (s - 6c)
    vaddsd  %xmm0, %xmm7, %xmm7
    vmovsd  %xmm7, (%r11,%rdx)
    subq    $8, %rdx
    cmpq    %r12, %rdx
    jge     .Lscal                  # signed test: bound may be 0

.Lrowadv:
    addq    %rsi, %r8               # advance all row pointers by one row
    addq    %rsi, %r9
    addq    %rsi, %r10
    addq    %rsi, %r11
    addq    %rsi, %rax
    addq    %rsi, %rcx
    decq    %r15
    jnz     .Lrow

    # --- next plane i = 1 .. n-2 ----------------------------------------------
    incq    %r14
    movq    %rsi, %rdx
    shrq    $3, %rdx
    subq    $2, %rdx                # ni = n - 2
    cmpq    %r14, %rdx
    jae     .Lplane

    xchgq   %rbx, %rbp              # swap in/out for the second half step
    decq    %r13
    jnz     .Lsweep

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .p2align 3
.LC6:
    .double 6.0
.LC125:
    .double 0.125
