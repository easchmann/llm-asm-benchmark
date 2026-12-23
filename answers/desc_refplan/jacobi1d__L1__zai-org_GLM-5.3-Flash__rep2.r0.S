# jacobi1d(tsteps, n, A, B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B (System V)
#
# Each half-step computes dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 for
# i in [1, n-2], where src/dst are (rdx, rcx) respectively; then the pointers
# are swapped.  2*tsteps half-steps are taken, so after an even number of
# half-steps the pointers are back to their original roles (A -> B, B -> A).
#
# The interior [1, n-2] is split into a 4-wide AVX vector part and a scalar
# remainder.  Vector part: i from 1 while i < 1 + ((n-2) & -4), step 4.
# For the 4 lanes {i..i+3} it loads three unaligned vectors based at
# src + 8*i - 8, src + 8*i, src + 8*i + 8 and adds them; lane k then holds
# src[i+k-1] + src[i+k] + src[i+k+1], matching the scalar formula exactly.
# The highest index touched by the vector loads is ((n-2)&-4) + 1 <= n-1.

    .text
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    # ymm2 = 3.0 broadcast to all four double lanes
    vbroadcastsd .Lthree(%rip), %ymm2

    # rdi = 2 * tsteps (number of half-steps)
    add %rdi, %rdi

    # r8 = exclusive end of vector part = 1 + ((n - 2) & -4)
    lea -2(%rsi), %r8
    and $-4, %r8
    lea 1(%r8), %r8

    # r9 = exclusive end of interior = n - 1
    lea -1(%rsi), %r9

.Lhalf:
    mov $1, %rax                # i = 1
    cmp %r8, %rax
    jae .Lscalar

.Lvec:
    # load src[i-1..i+2], src[i..i+3], src[i+1..i+4]
    vmovupd -8(%rdx,%rax,8), %ymm0
    vmovupd  0(%rdx,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd  8(%rdx,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    add $4, %rax
    cmp %r8, %rax
    jb .Lvec

.Lscalar:
    cmp %r9, %rax
    jae .Lendswap

.Lsc:
    vmovsd -8(%rdx,%rax,8), %xmm0
    vaddsd 0(%rdx,%rax,8), %xmm0, %xmm0
    vaddsd 8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%rax,8)
    inc %rax
    cmp %r9, %rax
    jb .Lsc

.Lendswap:
    xchg %rdx, %rcx             # swap source and destination pointers
    dec %rdi
    jnz .Lhalf

    vzeroupper
    ret

    .section .rodata
    .p2align 4
.Lthree:
    .double 3.0, 3.0, 3.0, 3.0
