# heat3d.S -- 3D 7-point heat stencil, x86-64, GNU assembler, AT&T syntax.
#
#   void heat3d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 argument registers:
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Element (i,j,k) of an n x n x n array lives at byte offset
#   8*((i*n + j)*n + k).
#
# The update written as an algebraically equal single-multiply form:
#   C + 0.125*(I2 - 2C + I1) + 0.125*(J2 - 2C + J1) + 0.125*(K2 - 2C + K1)
#     == 0.125 * (2*C + I1 + I2 + J1 + J2 + K1 + K2)
#
# Strategy: 2*tsteps identical sweeps; after every sweep the src/dst base
# pointers (r14/r15) are exchanged, which implements the A<-B and B<-A
# half-steps with one copy of the kernel code.  Each sweep walks src/dst
# with two advancing pointers (r10/r11) over i = 1..n-2, j = 1..n-2, and a
# k row of n-2 elements processed as (n-2)/4 AVX vectors plus (n-2)%4
# scalar elements.  Only interior elements are ever stored.
#
# Register use (after the prologue):
#   r14 = src base          r15 = dst base (xchg'd each sweep)
#   rdx = sweep counter = 2*tsteps
#   rsi = n2 = n-2          rcx = per-row k trip counters
#   rbx = s1  = 8*n         r12 = -s1
#   rbp = s2  = 8*n*n       r13 = -s2
#   rax = iskip = s2 - n2*s1  (plane-end fixup, loop invariant)
#   r8  = i counter         r9  = j counter
#   r10 = src walker        r11 = dst walker
#   ymm7/xmm7 = 0.125 broadcast to all lanes
#   ymm0-ymm3, xmm0-xmm3 = kernel temporaries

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

    # ---- one-time derived values (order preserves live argument regs) ----
    movq    %rdx, %r14              # r14 = A (src of first sweep)
    movq    %rcx, %r15              # r15 = B (dst of first sweep)
    leaq    (%rdi,%rdi), %rdx       # rdx = 2*tsteps  (sweep count)
    leaq    (,%rsi,8), %rbx         # rbx = s1 = 8*n          (j stride, bytes)
    movq    %rsi, %rax
    imulq   %rsi, %rax              # rax = n*n
    leaq    (,%rax,8), %rbp         # rbp = s2 = 8*n*n        (i stride, bytes)
    movq    %rbx, %r12
    negq    %r12                    # r12 = -s1
    movq    %rbp, %r13
    negq    %r13                    # r13 = -s2
    leaq    -2(%rsi), %rsi          # rsi = n2 = n-2          (interior extent)
    movq    %rsi, %rax
    imulq   %rbx, %rax              # rax = n2*s1
    negq    %rax
    addq    %rbp, %rax              # rax = iskip = s2 - n2*s1 = 16*n
    vbroadcastsd .Lc125(%rip), %ymm7   # ymm7 = {0.125, 0.125, 0.125, 0.125}

    # ================= sweep loop: 2*tsteps iterations =================
    .p2align 4
.Lsweep:
    # walkers start at element (1,1,1): base + s2 + s1 + 8
    leaq    8(%r14,%rbx), %r10
    addq    %rbp, %r10
    leaq    8(%r15,%rbx), %r11
    addq    %rbp, %r11
    movq    %rsi, %r8               # i = n2 planes (1 .. n-2)

.Li_loop:
    movq    %rsi, %r9               # j = n2 rows (1 .. n-2)

.Lj_loop:
    # ---- k row: n2 elements, vector part = n2 >> 2 quadruples ----
    movq    %rsi, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Lk_tail                # n2 < 4: straight to scalar tail

    .p2align 4
.Lk_vec:
    vmovupd (%r10), %ymm0           # C  = src[i][j][k..k+3]
    vmovupd -8(%r10), %ymm1         # K1 = src[i][j][k-1..]
    vaddpd  8(%r10), %ymm1, %ymm1   # K1 + K2   (K2 at k+1)
    vmovupd (%r10,%r12), %ymm2      # J1 = src[i][j-1][k..]
    vaddpd  (%r10,%rbx), %ymm2, %ymm2   # J1 + J2   (J2 at j+1)
    vmovupd (%r10,%r13), %ymm3      # I1 = src[i-1][j][k..]
    vaddpd  (%r10,%rbp), %ymm3, %ymm3   # I1 + I2   (I2 at i+1)
    vaddpd  %ymm0, %ymm0, %ymm0     # 2*C
    vaddpd  %ymm2, %ymm1, %ymm1     # (K1+K2) + (J1+J2)
    vaddpd  %ymm3, %ymm1, %ymm1     #   + (I1+I2)
    vaddpd  %ymm0, %ymm1, %ymm1     #   + 2*C
    vmulpd  %ymm7, %ymm1, %ymm1     # * 0.125
    vmovupd %ymm1, (%r11)           # dst[i][j][k..k+3]
    addq    $32, %r10
    addq    $32, %r11
    decq    %rcx
    jnz     .Lk_vec

.Lk_tail:
    # ---- remainder: n2 & 3 scalar elements ----
    movq    %rsi, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lrow_done

    .p2align 4
.Lk_scalar:
    vmovsd  (%r10), %xmm0           # C
    vmovsd  -8(%r10), %xmm1         # K1
    vaddsd  8(%r10), %xmm1, %xmm1   # K1 + K2
    vmovsd  (%r10,%r12), %xmm2      # J1
    vaddsd  (%r10,%rbx), %xmm2, %xmm2   # J1 + J2
    vmovsd  (%r10,%r13), %xmm3      # I1
    vaddsd  (%r10,%rbp), %xmm3, %xmm3   # I1 + I2
    vaddsd  %xmm0, %xmm0, %xmm0     # 2*C
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jnz     .Lk_scalar

.Lrow_done:
    # walkers now sit at (i,j,n-1); +16 bytes lands on (i,j+1,1)
    addq    $16, %r10
    addq    $16, %r11
    decq    %r9
    jnz     .Lj_loop

    # walkers sit at (i,n-1,1); iskip lands on (i+1,1,1)
    addq    %rax, %r10
    addq    %rax, %r11
    decq    %r8
    jnz     .Li_loop

    xchgq   %r14, %r15              # swap src/dst for the other half-step
    decq    %rdx
    jnz     .Lsweep

    # ================= epilogue =================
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
    .p2align 3
.Lc125:
    .double 0.125
