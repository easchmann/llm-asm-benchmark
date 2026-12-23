# void heat3d(long tsteps, long n, double *A, double *B)
# SysV x86-64 calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

.text
.globl heat3d
.type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12    # tsteps
    movq    %rsi, %r13    # n
    movq    %rdx, %r14    # A (initially src)
    movq    %rcx, %r15    # B (initially dst)

    # Constants
    movsd   $.Lconst_025, %xmm0   # 0.25
    movsd   $.Lconst_0125, %xmm1  # 0.125

    # Compute byte strides
    # byte_i_stride = 8 * n * n
    # byte_j_stride = 8 * n
    movq    %r13, %r9
    imulq   %r13, %r9       # r9 = n * n
    salq    $3, %r9         # r9 = 8 * n * n (byte stride for i)

    movq    %r13, %r10
    salq    $3, %r10        # r10 = 8 * n (byte stride for j)

    # n-2 for loop bounds
    movq    %r13, %r11
    subq    $2, %r11        # r11 = n - 2

.outer_loop:
    # Half-step: src = r14, dst = r15
    # Triple loop: i=1..n-2, j=1..n-2, k=1..n-2

    movq    $1, %rdi        # i = 1
.i_loop:
    movq    $1, %rsi        # j = 1
.j_loop:
    movq    $1, %rdx        # k = 1

    # Precompute base offset for this (i, j) row in bytes:
    # base = i * (8*n*n) + j * (8*n)
    # We'll add k*8 in the inner loop.
    movq    %rdi, %rax
    imulq   %r9, %rax       # rax = i * 8*n*n
    movq    %rsi, %rcx
    imulq   %r10, %rcx      # rcx = j * 8*n
    addq    %rcx, %rax      # rax = base offset for (i,j,0)

    movq    %rax, %r8       # r8 = running byte offset, start at base + 0
    addq    $8, %r8         # r8 = base + 8 (k=1)

    movq    $1, %rdx        # k = 1
.k_loop:
    # r8 = byte offset for current (i, j, k)

    # Load center
    movsd   0(%r14,%r8), %xmm2

    # Load and sum 6 neighbors into xmm3
    # n0: i-1 direction, offset - 8*n*n
    leaq    -8(%r9), %rcx   # This won't work for large strides. Use sub.
    # Actually, let me compute addresses directly.
    movq    %r8, %rcx
    subq    %r9, %rcx
    movsd   0(%r14,%rcx), %xmm3      # xmm3 = A[i-1,j,k]

    # n1: i+1 direction, offset + 8*n*n
    movq    %r8, %rcx
    addq    %r9, %rcx
    movsd   0(%r14,%rcx), %xmm4
    addsd   %xmm4, %xmm3             # xmm3 += A[i+1,j,k]

    # n2: j-1 direction, offset - 8*n
    movq    %r8, %rcx
    subq    %r10, %rcx
    movsd   0(%r14,%rcx), %xmm4
    addsd   %xmm4, %xmm3             # xmm3 += A[i,j-1,k]

    # n3: j+1 direction, offset + 8*n
    movq    %r8, %rcx
    addq    %r10, %rcx
    movsd   0(%r14,%rcx), %xmm4
    addsd   %xmm4, %xmm3             # xmm3 += A[i,j+1,k]

    # n4: k-1 direction, offset - 8
    movq    %r8, %rcx
    subq    $8, %rcx
    movsd   0(%r14,%rcx), %xmm4
    addsd   %xmm4, %xmm3             # xmm3 += A[i,j,k-1]

    # n5: k+1 direction, offset + 8
    movq    %r8, %rcx
    addq    $8, %rcx
    movsd   0(%r14,%rcx), %xmm4
    addsd   %xmm4, %xmm3             # xmm3 += A[i,j,k+1]

    # Now xmm3 = sum of 6 neighbors
    # Compute result = 0.25 * center + 0.125 * sum
    mulsd   %xmm0, %xmm2             # xmm2 = 0.25 * center
    mulsd   %xmm1, %xmm3             # xmm3 = 0.125 * sum
    addsd   %xmm2, %xmm3             # xmm3 = 0.25*center + 0.125*sum

    # Store to dst
    storesd %xmm3, 0(%r15,%r8)

    # Next k
    addq    $8, %r8
    addq    $1, %rdx
    cmpq    %rdx, %r11
    jle     .k_loop

    # Next j
    addq    $1, %rsi
    cmpq    %rsi, %r11
    jle     .j_loop

    # Next i
    addq    $1, %rdi
    cmpq    %rdi, %r11
    jle     .i_loop

    # Half-step done. Swap src and dst.
    xchgq   %r14, %r15

    # Decrement tsteps counter
    decq    %r12
    jnz     .outer_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size heat3d, .-heat3d

.rodata
.align 8
.Lconst_025:
    .double 0.25
.Lconst_0125:
    .double 0.125
