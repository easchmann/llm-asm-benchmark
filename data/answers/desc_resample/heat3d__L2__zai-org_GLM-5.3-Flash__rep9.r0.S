# ---------------------------------------------------------------------------
# heat3d.S -- 3D heat equation stencil (explicit scheme), GNU as, AT&T
# syntax, x86-64 System V ABI, Linux.
#
# void heat3d(long tsteps, long n, double *A, double *B);
#
# Per time step:  B = A + 0.125*(lap)   (interior 1..n-2 only)
#                 A = B + 0.125*(lap)
# where lap is the discrete 3D Laplacian. Boundaries are never written.
# Algebraically:  new = 0.25*center + 0.125*(sum of the 6 neighbours).
#
# Requires AVX (no AVX-512, no FMA needed). Leaf function, no calls.
# ---------------------------------------------------------------------------
        .text
        .globl  heat3d
        .type   heat3d, @function

# ---------------------------------------------------------------------------
# KERNEL src, dst : one full sweep, computing dst = stencil(src) on the
# interior.  Preserved across the kernel: rdi (tsteps), rsi (n),
# r10 (8*n^2), r13 (8*n), src, dst.
# Workspace: rax (scratch / k counters), rbx (center row), r12 (dst row),
# r8 (i+1 plane), r9 (i-1 plane), r15 (j+1 row), rbp (j-1 row),
# r11 (i counter), r14 (j counter).  Vector constants: ymm14=0.125, ymm15=0.25.
# ---------------------------------------------------------------------------
.macro  KERNEL src, dst
        leaq    -2(%rsi), %r11          # i = n-2 down to 1
.Li\@:
        # byte offset of the (i, j=n-2, k=1) center element:
        #   i*8n^2 + (n-2)*8n + 8 = i*n2b + n2b - 2*N2 + 8
        movq    %r11, %rax
        imulq   %r10, %rax              # i * n2b
        addq    %r10, %rax              # (i+1) * n2b
        subq    %r13, %rax
        subq    %r13, %rax              # - 2*(8n)
        addq    $8, %rax                # k = 1
        leaq    (\src, %rax, 1), %rbx   # center row (j = n-2, k = 1)
        leaq    (\dst, %rax, 1), %r12   # matching destination row
        leaq    -2(%rsi), %r14          # j = n-2 down to 1
.Lj\@:
        leaq    (%rbx, %rsi, 8), %r15   # row (i, j+1) at k=1
        movq    %rbx, %rbp
        subq    %r13, %rbp              # row (i, j-1) at k=1
        leaq    (%rbx, %r10, 1), %r8    # plane (i+1, j) at k=1
        movq    %rbx, %r9
        subq    %r10, %r9               # plane (i-1, j) at k=1

        # ---- vector part: k = 1 .. n-5, blocks of 4 (V = max(0, n-5)) ----
        # All 4-lane loads/stores stay inside the row: left read k-1..k+2,
        # center k..k+3, right k+1..k+4, and k+4 <= n-1 exactly for k <= n-5.
        leaq    -5(%rsi), %rax
        testq   %rax, %rax
        jle     .Lsc\@
.Lv\@:
        vmovupd (%rbx), %ymm0           # center (k .. k+3)
        vmovupd 32(%rbx), %ymm1         # center (k+1 .. k+4)
        vmovupd -32(%rbx), %ymm2        # center (k-1 .. k+2)
        vmovupd (%r8), %ymm3            # i+1 plane
        vmovupd (%r9), %ymm4            # i-1 plane
        vmovupd (%r15), %ymm5           # j+1 row
        vmovupd (%rbp), %ymm6           # j-1 row
        vaddpd  %ymm2, %ymm1, %ymm1     # left + right
        vaddpd  %ymm4, %ymm3, %ymm3     # Ip + Im
        vaddpd  %ymm6, %ymm5, %ymm5     # Jp + Jm
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm5, %ymm1, %ymm1     # sum of the 6 neighbours
        vmulpd  %ymm14, %ymm1, %ymm1    # sum * 0.125
        vmulpd  %ymm15, %ymm0, %ymm0    # center * 0.25
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r12)
        addq    $32, %rbx
        addq    $32, %r12
        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r15
        addq    $32, %rbp
        decq    %rax
        jnz     .Lv\@
.Lsc\@:
        # ---- scalar tail: T = min(n-2, 3) points ----
        # (For n >= 7 the vector part covers 1..n-5, leaving exactly 3;
        #  for n <= 6 the vector part is empty and n-2 <= 4... the tail is
        #  n-2 points, capped at 3 only when n >= 5 -- hence min(n-2,3).)
        movq    %rsi, %rax
        addq    $-2, %rax
        cmpq    $3, %rax
        jbe     .Ls\@
        movq    $3, %rax
.Ls\@:
        vmovsd  (%rbx), %xmm0           # center (k)
        vmovsd  8(%rbx), %xmm1          # k+1
        vmovsd  -8(%rbx), %xmm2         # k-1
        vmovsd  (%r8), %xmm3
        vmovsd  (%r9), %xmm4
        vmovsd  (%r15), %xmm5
        vmovsd  (%rbp), %xmm6
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm5, %xmm1, %xmm1     # sum of the 6 neighbours
        vmulsd  %xmm14, %xmm1, %xmm1    # sum * 0.125
        vmulsd  %xmm15, %xmm0, %xmm0    # center * 0.25
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12)
        addq    $8, %rbx
        addq    $8, %r12
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r15
        addq    $8, %rbp
        decq    %rax
        jnz     .Ls\@

        # advance both rows to the next (smaller) j
        subq    %r13, %rbx
        subq    %r13, %r12
        decq    %r14
        jnz     .Lj\@
        decq    %r11
        jnz     .Li\@
.endm

# ---------------------------------------------------------------------------
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # rdi = tsteps, rsi = n, rdx = A, rcx = B
        movq    %rsi, %r13
        shlq    $3, %r13                # r13 = NB  = 8*n   (j-row stride, bytes)
        movq    %rsi, %rax
        imulq   %rsi, %rax              # n^2
        shlq    $3, %rax
        movq    %rax, %r10              # r10 = n2b = 8*n^2 (i-plane stride, bytes)

        vmovapd .LC125(%rip), %ymm14    # 0.125 x4
        vmovapd .LC25(%rip),  %ymm15    # 0.25  x4

.Ltloop:
        KERNEL  %rdx, %rcx              # B = stencil(A)
        KERNEL  %rcx, %rdx              # A = stencil(B)
        decq    %rdi
        jnz     .Ltloop

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

# ---------------------------------------------------------------------------
        .section .rodata
        .align  32
.LC125:
        .double 0.125, 0.125, 0.125, 0.125
.LC25:
        .double 0.25, 0.25, 0.25, 0.25
