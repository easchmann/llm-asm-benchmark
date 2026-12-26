    .file   "heat3d.s"
    .text
    .globl heat3d
    .type   heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B
# Uses SSE2/AVX. No AVX-512.

heat3d:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %rbp
    pushq   %r10
    pushq   %r11
    pushq   %r9
    pushq   %r8
    pushq   %rax
    pushq   %rcx
    pushq   %rdx

    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # Precompute n*n
    movq    %r13, %rax
    imulq   %r13, %rax
    movq    %rax, %rbp      # rbp = n*n

    # Precompute n-3 for loop bounds
    leaq    -3(%r13), %r8   # r8 = n-3

    # Main time loop
    testq   %r12, %r12
    je      .Lall_done

.Ltime_loop:
    # ---- Pass 1: A -> B ----
    # B[idx] = A[idx] + 0.125*(A[idx-n*n]+A[idx+n*n]+A[idx-n]+A[idx+n]+A[idx-1]+A[idx+1] - 6*A[idx])
    #        = 0.25*A[idx] + 0.125*(sum of 6 neighbors)

    movq    $1, %r10        # i = 1
    cmplq   %r8, %r10       # i > n-3?
    jg      .Lpass1_end

.Li_p1:
    # r10 = i
    movq    %r10, %rax
    imulq   %rbp, %rax      # rax = i * n*n
    movq    %rax, %rcx      # save i*n*n

    movq    $1, %r11        # j = 1
    cmplq   %r8, %r11       # j > n-3?
    jg      .Li_p1_end

.Lj_p1:
    # r11 = j
    movq    %r11, %rax
    imulq   %r13, %rax      # rax = j*n
    addq    %rcx, %rax      # rax = i*n*n + j*n
    movq    %rax, %r9       # r9 = base offset for row (i,j)

    movq    $1, %rbx        # k = 1
    cmplq   %r8, %rbx       # k > n-3?
    jg      .Lj_p1_end

.Lk_p1:
    # rbx = k
    # idx = r9 + rbx
    movq    %r9, %rax
    addq    %rbx, %rax      # rax = idx

    # Pointers
    leaq    (%r14, %rax, 8), %r10   # r10 = &A[idx]  (using r10 as temp)

    # Load center
    movsd   (%r10), %xmm0        # xmm0 = A[idx]

    # Load neighbors
    # idx - n*n
    movq    %r9, %r10
    addq    %rbx, %r10
    subq    %rbp, %r10
    leaq    (%r14, %r10, 8), %r10
    movsd   (%r10), %xmm1        # xmm1 = A[idx - n*n]

    # idx + n*n
    movq    %r9, %r10
    addq    %rbx, %r10
    addq    %rbp, %r10
    leaq    (%r14, %r10, 8), %r10
    movsd   (%r10), %xmm2        # xmm2 = A[idx + n*n]

    # idx - n
    movq    %r9, %r10
    addq    %rbx, %r10
    subq    %r13, %r10
    leaq    (%r14, %r10, 8), %r10
    movsd   (%r10), %xmm3        # xmm3 = A[idx - n]

    # idx + n
    movq    %r9, %r10
    addq    %rbx, %r10
    addq    %r13, %r10
    leaq    (%r14, %r10, 8), %r10
    movsd   (%r10), %xmm4        # xmm4 = A[idx + n]

    # idx - 1
    movq    %r9, %r10
    addq    %rbx, %r10
    subq    $1, %r10
    leaq    (%r14, %r10, 8), %r10
    movsd   (%r10), %xmm5        # xmm5 = A[idx - 1]

    # idx + 1
    movq    %r9, %r10
    addq    %rbx, %r10
    addq    $1, %r10
    leaq    (%r14, %r10, 8), %r10
    movsd   (%r10), %xmm6        # xmm6 = A[idx + 1]

    # Compute: result = 0.25*xmm0 + 0.125*(xmm1+xmm2+xmm3+xmm4+xmm5+xmm6)
    # Sum of neighbors
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    # 0.125 * sum of neighbors
    # 0.125 = 0x3FC0000000000000
    movq    $0x3FC0000000000000, %r10
    movsd   %r10, %xmm7
    mulsd   %xmm7, %xmm1

    # 0.25 * center
    # 0.25 = 0x3FE0000000000000
    movq    $0x3FE0000000000000, %r10
    movsd   %r10, %xmm7
    mulsd   %xmm0, %xmm7

    # Add
    addsd   %xmm1, %xmm7

    # Store to B[idx]
    leaq    (%r15, %rax, 8), %r10
    movsd   %xmm7, (%r10)

    # Next k
    addq    $1, %rbx
    cmplq   %r8, %rbx
    jg      .Lj_p1_end

    jmp     .Lk_p1

.Lj_p1_end:
    addq    $1, %r11
    cmplq   %r8, %r11
    jg      .Li_p1_end

    jmp     .Lj_p1

.Li_p1_end:
    addq    $1, %r10
    cmplq   %r8, %r10
    jg      .Lpass1_end

    jmp     .Li_p1

.Lpass1_end:
    # ---- Pass 2: B -> A ----
    # Same as pass 1 but read from B (r15) and write to A (r14)

    movq    $1, %r10        # i = 1
    cmplq   %r8, %r10
    jg      .Lpass2_end

.Li_p2:
    # r10 = i
    movq    %r10, %rax
    imulq   %rbp, %rax      # rax = i * n*n
    movq    %rax, %rcx      # save i*n*n

    movq    $1, %r11        # j = 1
    cmplq   %r8, %r11
    jg      .Li_p2_end

.Lj_p2:
    # r11 = j
    movq    %r11, %rax
    imulq   %r13, %rax      # rax = j*n
    addq    %rcx, %rax      # rax = i*n*n + j*n
    movq    %rax, %r9       # r9 = base offset for row (i,j)

    movq    $1, %rbx        # k = 1
    cmplq   %r8, %rbx
    jg      .Lj_p2_end

.Lk_p2:
    # rbx = k
    # idx = r9 + rbx
    movq    %r9, %rax
    addq    %rbx, %rax      # rax = idx

    # Read from B (r15)
    leaq    (%r15, %rax, 8), %r10

    # Load center
    movsd   (%r10), %xmm0        # xmm0 = B[idx]

    # Load neighbors
    # idx - n*n
    movq    %r9, %r10
    addq    %rbx, %r10
    subq    %rbp, %r10
    leaq    (%r15, %r10, 8), %r10
    movsd   (%r10), %xmm1        # xmm1 = B[idx - n*n]

    # idx + n*n
    movq    %r9, %r10
    addq    %rbx, %r10
    addq    %rbp, %r10
    leaq    (%r15, %r10, 8), %r10
    movsd   (%r10), %xmm2        # xmm2 = B[idx + n*n]

    # idx - n
    movq    %r9, %r10
    addq    %rbx, %r10
    subq    %r13, %r10
    leaq    (%r15, %r10, 8), %r10
    movsd   (%r10), %xmm3        # xmm3 = B[idx - n]

    # idx + n
    movq    %r9, %r10
    addq    %rbx, %r10
    addq    %r13, %r10
    leaq    (%r15, %r10, 8), %r10
    movsd   (%r10), %xmm4        # xmm4 = B[idx + n]

    # idx - 1
    movq    %r9, %r10
    addq    %rbx, %r10
    subq    $1, %r10
    leaq    (%r15, %r10, 8), %r10
    movsd   (%r10), %xmm5        # xmm5 = B[idx - 1]

    # idx + 1
    movq    %r9, %r10
    addq    %rbx, %r10
    addq    $1, %r10
    leaq    (%r15, %r10, 8), %r10
    movsd   (%r10), %xmm6        # xmm6 = B[idx + 1]

    # Compute: result = 0.25*xmm0 + 0.125*(xmm1+xmm2+xmm3+xmm4+xmm5+xmm6)
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    movq    $0x3FC0000000000000, %r10
    movsd   %r10, %xmm7
    mulsd   %xmm7, %xmm1

    movq    $0x3FE0000000000000, %r10
    movsd   %r10, %xmm7
    mulsd   %xmm0, %xmm7

    addsd   %xmm1, %xmm7

    # Store to A[idx]
    leaq    (%r14, %rax, 8), %r10
    movsd   %xmm7, (%r10)

    # Next k
    addq    $1, %rbx
    cmplq   %r8, %rbx
    jg      .Lj_p2_end

    jmp     .Lk_p2

.Lj_p2_end:
    addq    $1, %r11
    cmplq   %r8, %r11
    jg      .Li_p2_end

    jmp     .Lj_p2

.Li_p2_end:
    addq    $1, %r10
    cmplq   %r8, %r10
    jg      .Lpass2_end

    jmp     .Li_p2

.Lpass2_end:
    # Next time step
    decq    %r12
    jg      .Ltime_loop

.Lall_done:
    popq    %rdx
    popq    %rcx
    popq    %rax
    popq    %r8
    popq    %r9
    popq    %r11
    popq    %r10
    popq    %rbp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size heat3d, .-heat3d
