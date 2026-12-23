# -----------------------------------------------------------------------------
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# 1-D Jacobi stencil (Polybench-style), 2nd-order:
#   repeat tsteps times:
#     for i in [1, n-2]:  B[i] = (A[i-1] + 2*A[i] + A[i+1]) * 0.25
#     for i in [1, n-2]:  A[i] = (B[i-1] + 2*B[i] + B[i+1]) * 0.25
#
# Elements 0 and n-1 of both arrays are read but never written.
#
# AXV2 vectorization: the interior range [1, n-2] is split into
#   - a scalar prologue (i = 1..3),
#   - a fully-in-range 4-lane AVX main loop (i = j..j+3 with j % 4 == 0 and
#     j+3 <= n-2, so no out-of-range lanes are ever written or read),
#   - a scalar epilogue for the remaining < 4 elements.
# All vector loads/stores use the unaligned forms (vmovupd), which are safe
# for any runtime alignment of A and B.
# -----------------------------------------------------------------------------
    .section .rodata
    .balign 32
.LC_vec_two:
    .double 2.0, 2.0, 2.0, 2.0
.LC_vec_qtr:
    .double 0.25, 0.25, 0.25, 0.25
.LC_scalar_qtr:
    .double 0.25

    .text
    .globl jacobi1d
    .type  jacobi1d, @function
# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
jacobi1d:
    vmovapd .LC_vec_two(%rip), %ymm4        # {2,2,2,2} (kept for symmetry; multiply by 0.25 used)
    vmovapd .LC_vec_qtr(%rip), %ymm5        # {0.25,0.25,0.25,0.25}
    vmovsd  .LC_scalar_qtr(%rip), %xmm7     # scalar 0.25

.Ltimestep:
    # One full timestep: sweep 1: B <- f(A); sweep 2: A <- f(B).
    # %rdx = source array, %rcx = destination array for this half-sweep.

    lea -1(%rsi), %r9                       # %r9 = n-1 = exclusive upper bound (last written: n-2)
    mov $1, %r8                             # i = 1

.Lpro:                                      # --- scalar prologue: i = 1..3 ---
    cmp $4, %r8
    jge .Lvpre
    cmp %r9, %r8                            # also stop if i reached n-1
    jge .Lepi
    movsd (%rdx,%r8,8), %xmm0               # A[i]
    addsd %xmm0, %xmm0                      # 2*A[i]
    movsd -8(%rdx,%r8,8), %xmm1             # A[i-1]
    addsd %xmm1, %xmm0
    movsd 8(%rdx,%r8,8), %xmm1              # A[i+1]
    addsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0                      # * 0.25
    movsd %xmm0, (%rcx,%r8,8)
    inc %r8
    jmp .Lpro

.Lvpre:                                     # --- AVX main loop ---
    mov $4, %r10                            # j = 4 (first multiple of 4 with j >= i_lo+3 = 4)
    lea 3(%r10), %r11
    cmp %r9, %r11                           # need j+3 <= n-2  <=>  j+3 < n-1
    jge .Lepi
.Lvloop:
    vmovupd -8(%rdx,%r10,8), %ymm0          # A[j-1 .. j+2]
    vmovupd (%rdx,%r10,8), %ymm1            # A[j   .. j+3]
    vmovupd 8(%rdx,%r10,8), %ymm2           # A[j+1 .. j+4]
    vaddpd %ymm0, %ymm1, %ymm1              # A[i] + A[i-1]
    vaddpd %ymm2, %ymm1, %ymm1              # + A[i+1]
    vmulpd %ymm5, %ymm1, %ymm1              # * 0.25
    vmovupd %ymm1, (%rcx,%r10,8)            # B[j .. j+3]
    add $4, %r10
    lea 3(%r10), %r11
    cmp %r9, %r11                           # continue while j+3 < n-1
    jl .Lvloop
    mov %r10, %r8                           # epilogue starts after the last full vector

.Lepi:                                      # --- scalar epilogue: remaining < 4 elements ---
    cmp %r9, %r8
    jge .Lnext
    movsd (%rdx,%r8,8), %xmm0
    addsd %xmm0, %xmm0
    movsd -8(%rdx,%r8,8), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rdx,%r8,8), %xmm1
    addsd %xmm1, %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%rcx,%r8,8)
    inc %r8
    jmp .Lepi

.Lnext:
    # Swap roles: A <-> B for the second half-sweep of this timestep.
    mov %rdx, %rax
    mov %rcx, %rdx
    mov %rax, %rcx
    dec %rdi
    jnz .Ltimestep

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
