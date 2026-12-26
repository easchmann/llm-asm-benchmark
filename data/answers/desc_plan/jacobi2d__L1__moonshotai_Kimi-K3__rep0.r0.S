# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# One timestep = two sweeps (B <- f(A), then A <- f(B)). A single sweep
# routine is used with src/dst pointers swapped after each sweep; the total
# sweep count 2*tsteps is even, so pointers always end in their original roles.
#
# Per sweep, for rows i = 1..n-2 and interior columns j = 1..n-2:
#   dst[i][j] = 0.2 * ((((src[i][j] + src[i][j-1]) + src[i][j+1])
#                        + src[i+1][j]) + src[i-1][j])
# Additions kept in C left-to-right order. Border rows/columns are read
# (as stencil neighbors) but never stored.
#
# Register use:
#   r12 = sweeps remaining (2*tsteps)      rbx = row stride in bytes (8*n)
#   r13 = n                                rbp = vector limit 8*n - 40 (j <= n-5)
#   r14 = src base                         rsi = scalar limit 8*n - 16 (j <= n-2)
#   r15 = dst base                         ymm7 = broadcast 0.2 (xmm7 low = 0.2)
#   rcx = rows remaining this sweep        r8  = column byte offset (8*j)
#   r9  = dst row pointer                  r10 = src center row pointer
#   r11 = src up row pointer               rdx = src down row pointer

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    (%rdi,%rdi), %r12           # sweeps = 2 * tsteps
    movq    %rsi, %r13                  # save n
    leaq    (,%rsi,8), %rbx             # row stride = 8*n bytes
    leaq    -40(%rbx), %rbp             # vector loop limit: r8 <= 8n-40  (j <= n-5)
    leaq    -16(%rbx), %rsi             # scalar loop limit: r8 <= 8n-16  (j <= n-2)
    movq    %rdx, %r14                  # src = A
    movq    %rcx, %r15                  # dst = B
    vbroadcastsd .LC0(%rip), %ymm7      # 0.2 in all four lanes

.Lsweep_loop:
    testq   %r12, %r12
    jz      .Ldone

    # Row pointers for i = 1
    leaq    (%r15,%rbx), %r9            # dst  row 1
    leaq    (%r14,%rbx), %r10           # src  row 1 (center)
    movq    %r14, %r11                  # src  row 0 (up)
    leaq    (%r14,%rbx,2), %rdx         # src  row 2 (down)
    leaq    -2(%r13), %rcx              # row count = n - 2

.Lrow_loop:
    movl    $8, %r8d                    # j = 1 -> byte offset 8

    # Vector part: 4 doubles per iteration.
    # Guard r8 <= 8n-40 keeps stores within j+3 <= n-2 and the right-neighbor
    # load within column n-1 (boundary, in bounds, never written).
.Lvec_loop:
    cmpq    %rbp, %r8
    jg      .Lvec_done
    vmovupd (%r10,%r8), %ymm0           # center
    vaddpd  -8(%r10,%r8), %ymm0, %ymm0  # + left
    vaddpd   8(%r10,%r8), %ymm0, %ymm0  # + right
    vaddpd  (%rdx,%r8), %ymm0, %ymm0    # + down
    vaddpd  (%r11,%r8), %ymm0, %ymm0    # + up
    vmulpd  %ymm7, %ymm0, %ymm0         # * 0.2
    vmovupd %ymm0, (%r9,%r8)
    addq    $32, %r8
    jmp     .Lvec_loop
.Lvec_done:

    # Scalar tail: remaining 0..3 columns, up to j = n-2.
.Lscalar_loop:
    cmpq    %rsi, %r8
    jg      .Lscalar_done
    vmovsd  (%r10,%r8), %xmm0           # center
    vaddsd  -8(%r10,%r8), %xmm0, %xmm0  # + left
    vaddsd   8(%r10,%r8), %xmm0, %xmm0  # + right
    vaddsd  (%rdx,%r8), %xmm0, %xmm0    # + down
    vaddsd  (%r11,%r8), %xmm0, %xmm0    # + up
    vmulsd  %xmm7, %xmm0, %xmm0         # * 0.2 (low lane of broadcast)
    vmovsd  %xmm0, (%r9,%r8)
    addq    $8, %r8
    jmp     .Lscalar_loop
.Lscalar_done:

    addq    %rbx, %r9                   # advance all row pointers one row
    addq    %rbx, %r10
    addq    %rbx, %r11
    addq    %rbx, %rdx
    decq    %rcx
    jnz     .Lrow_loop

    xchgq   %r14, %r15                  # src <-> dst for the next sweep
    decq    %r12
    jmp     .Lsweep_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
