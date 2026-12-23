    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B

    # We need to loop tsteps times.
    # Each step:
    #   For i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    #   For i in 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3

    # Let's set up:
    # n is the total number of elements. Interior is 1 to n-2, so count = n-2.
    # If n < 3, no work, but problem says n >= 3.

    movq    %rsi, %r12      # save n
    movq    %rdi, %r10      # save tsteps
    movq    %rdx, %r11      # save A
    movq    %rcx, %r8       # save B

    # If n < 3, return immediately. But problem says n >= 3.
    cmpq    $3, %r12
    jl      .Lend

    # count = n - 2
    subq    $2, %r12        # r12 = n - 2 (number of interior points)

    # We'll use a loop over tsteps.
    # For each step, we do two passes.

    xorl    %eax, %eax      # step counter? Actually we can just use r10 as counter.

.Louter:
    # Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    # i ranges from 1 to n-2 (inclusive), so index i, i-1, i+1.
    # In terms of pointer offsets from A:
    #   A[i-1] is at A + (i-1)*8
    #   A[i] is at A + i*8
    #   A[i+1] is at A + (i+1)*8

    # We can process in chunks. Let's try scalar for simplicity and correctness,
    # but use some vectorization if possible. Given the dependencies and small
    # stencil, scalar might be fine. Let's do scalar first.

    # Actually, let's think about vectorization. We can load vectors of A values.
    # For B[i] = (A[i-1] + A[i] + A[i+1]) / 3, this is a convolution.
    # We can load three vectors: A[i-1], A[i], A[i+1] for a block of i values.
    # But the offsets make it tricky. Let's try to process multiple i at once.

    # Let's use scalar approach for clarity, since vectorizing a 3-point stencil
    # with /3 is straightforward but the boundary conditions and the fact that
    # we're alternating between A and B make it a bit complex.

    # Actually, let's try a scalar loop. n can be large, but correctness first.

    movq    $1, %rbx        # i = 1
    movq    %r12, %r9       # r9 = n - 2 (loop count for interior points)

.Lpass1_inner:
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # A[i-1] = *(A + (i-1)*8)
    # A[i]   = *(A + i*8)
    # A[i+1] = *(A + (i+1)*8)

    movq    %rbx, %rax
    decq    %rax            # rax = i - 1
    imulq   $8, %rax        # rax = (i-1)*8
    addq    %r11, %rax      # rax = &A[i-1]
    movsd   (%rax), %xmm0   # xmm0 = A[i-1]

    movq    %rbx, %rax
    imulq   $8, %rax        # rax = i*8
    addq    %r11, %rax      # rax = &A[i]
    movsd   (%rax), %xmm1   # xmm1 = A[i]

    movq    %rbx, %rax
    incq    %rax            # rax = i + 1
    imulq   $8, %rax        # rax = (i+1)*8
    addq    %r11, %rax      # rax = &A[i+1]
    movsd   (%rax), %xmm2   # xmm2 = A[i+1]

    addsd   %xmm1, %xmm0    # xmm0 = A[i-1] + A[i]
    addsd   %xmm2, %xmm0    # xmm0 = A[i-1] + A[i] + A[i+1]

    # Divide by 3: multiply by (1/3)
    movsd   .LC0, %xmm3     # 1/3.0
    mulsd   %xmm3, %xmm0    # xmm0 = (A[i-1] + A[i] + A[i+1]) / 3

    # Store to B[i]
    movq    %rbx, %rax
    imulq   $8, %rax        # rax = i*8
    addq    %r8, %rax       # rax = &B[i]
    movsd   %xmm0, (%rax)

    incq    %rbx            # i++
    decq    %r9             # count--
    jne     .Lpass1_inner

    # Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    movq    $1, %rbx        # i = 1
    movq    %r12, %r9       # r9 = n - 2

.Lpass2_inner:
    # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movq    %rbx, %rax
    decq    %rax            # rax = i - 1
    imulq   $8, %rax        # rax = (i-1)*8
    addq    %r8, %rax       # rax = &B[i-1]
    movsd   (%rax), %xmm0   # xmm0 = B[i-1]

    movq    %rbx, %rax
    imulq   $8, %rax        # rax = i*8
    addq    %r8, %rax       # rax = &B[i]
    movsd   (%rax), %xmm1   # xmm1 = B[i]

    movq    %rbx, %rax
    incq    %rax            # rax = i + 1
    imulq   $8, %rax        # rax = (i+1)*8
    addq    %r8, %rax       # rax = &B[i+1]
    movsd   (%rax), %xmm2   # xmm2 = B[i+1]

    addsd   %xmm1, %xmm0    # xmm0 = B[i-1] + B[i]
    addsd   %xmm2, %xmm0    # xmm0 = B[i-1] + B[i] + B[i+1]

    mulsd   %xmm3, %xmm0    # xmm0 = (B[i-1] + B[i] + B[i+1]) / 3

    # Store to A[i]
    movq    %rbx, %rax
    imulq   $8, %rax        # rax = i*8
    addq    %r11, %rax      # rax = &A[i]
    movsd   %xmm0, (%rax)

    incq    %rbx            # i++
    decq    %r9             # count--
    jne     .Lpass2_inner

    decq    %r10            # tsteps--
    jne     .Louter

.Lend:
    ret

    .section .rodata
.LC0:
    .quad   0x3FD5555555555555  # 1.0/3.0 = 0.3333...
