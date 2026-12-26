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

    # Main time loop
    testq   %r12, %r12
    je      .Lall_done

.Ltime_loop:
    # ---- Pass 1: A -> B ----
    # for i = 1 to n-2
    #   for j = 1 to n-2
    #     for k = 1 to n-2
    #       idx = (i*n + j)*n + k
    #       B[idx] = 0.25*A[idx] + 0.125*(A[idx-n*n]+A[idx+n*n]+A[idx-n]+A[idx+n]+A[idx-1]+A[idx+1])

    movq    $1, %r10        # i = 1
    leaq    -3(%r13), %rax  # n-3
    cmplq   %r10, %rax
    jg      .Li_p1_start
    jmp     .Lpass1_end

.Li_p1_start:
.Li_p1:
    # r10 = i
    movq    %r10, %rax
    imulq   %rbp, %rax      # rax = i * n*n
    movq    %rax, %rcx      # save i*n*n

    movq    $1, %r11        # j = 1
    cmplq   %r11, %rax      # reuse: compare j with n-3
    # Need n-3 again
    leaq    -3(%r13), %rax
    cmplq   %r11, %rax
    jg      .Lj_p1_start
    jmp     .Li_p1_end

.Lj_p1_start:
.Lj_p1:
    # r11 = j
    # base offset for [i][j][0] in A = rcx + j*n
    movq    %r11, %rax
    imulq   %r13, %rax      # rax = j*n
    addq    %rcx, %rax      # rax = i*n*n + j*n
    movq    %rax, %r8       # r8 = base offset for row (i,j)

    movq    $1, %r9         # k = 1
    leaq    -3(%r13), %rax
    cmplq   %r9, %rax
    jg      .Lk_p1_start
    jmp     .Lj_p1_end

.Lk_p1_start:
.Lk_p1:
    # r9 = k
    # idx = r8 + r9
    addq    %r9, %rax
    # Wait, rax was clobbered. Let me use a different approach.
    # idx = r8 + r9
    # Let me just compute it directly.

    # I need to load 7 doubles from A and store 1 to B.
    # Let me use scalar SSE2 loads and stores.
    
    # Compute index
    movq    %r8, %rax
    addq    %r9, %rax       # rax = idx = (i*n+j)*n + k

    # Pointers
    leaq    (%r14, %rax, 8), %rdx   # rdx = &A[idx]

    # Load center
    movsd   (%rdx), %xmm0        # xmm0 = A[idx]

    # Load neighbors
    # idx - n*n
    movq    %rax, %rcx
    subq    %rbp, %rcx
    leaq    (%r14, %rcx, 8), %rax
    movsd   (%rax), %xmm1        # xmm1 = A[idx - n*n]

    # idx + n*n
    movq    %r8, %rax
    addq    %r9, %rax
    addq    %rbp, %rax
    leaq    (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm2        # xmm2 = A[idx + n*n]

    # idx - n
    movq    %r8, %rax
    addq    %r9, %rax
    subq    %r13, %rax
    leaq    (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm3        # xmm3 = A[idx - n]

    # idx + n
    movq    %r8, %rax
    addq    %r9, %rax
    addq    %r13, %rax
    leaq    (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm4        # xmm4 = A[idx + n]

    # idx - 1
    movq    %r8, %rax
    addq    %r9, %rax
    subq    $1, %rax
    leaq    (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm5        # xmm5 = A[idx - 1]

    # idx + 1
    movq    %r8, %rax
    addq    %r9, %rax
    addq    $1, %rax
    leaq    (%r14, %rax, 8), %rax
    movsd   (%rax), %xmm6        # xmm6 = A[idx + 1]

    # Now compute: result = 0.25*xmm0 + 0.125*(xmm1+xmm2+xmm3+xmm4+xmm5+xmm6)
    # sum of neighbors = xmm1 + xmm2 + xmm3 + xmm4 + xmm5 + xmm6
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    # 0.125 * sum
    # 0.125 = 1/8. We can multiply by 0.125 or shift.
    # Let's use a constant. 0.125 = 0x3FC0000000000000
    movq    $0x3FC0000000000000, %rax
    movsd   %rax, %xmm7
    mulsd   %xmm7, %xmm1

    # 0.25 * center
    # 0.25 = 0x3FE0000000000000
    movq    $0x3FE0000000000000, %rax
    movsd   %rax, %xmm7
    mulsd   %xmm0, %xmm7

    # Add
    addsd   %xmm1, %xmm7

    # Store to B[idx]
    movq    %r8, %rax
    addq    %r9, %rax
    leaq    (%r15, %rax, 8), %rax
    movsd   %xmm7, (%rax)

    # Next k
    addq    $1, %r9
    leaq    -3(%r13), %rax
    cmplq   %r9, %rax
    jg      .Lk_p1

    jmp     .Lj_p1_end

.Lj_p1_end:
    addq    $1, %r11
    leaq    -3(%r13), %rax
    cmplq   %r11, %rax
    jg      .Lj_p1

    jmp     .Li_p1_end

.Li_p1_end:
    addq    $1, %r10
    leaq    -3(%r13), %rax
    cmplq   %r10, %rax
    jg      .Li_p1

.Lpass1_end:
    # ---- Pass 2: B -> A ----
    # Same as pass 1 but read from B (r15) and write to A (r14)
    
    movq    $1, %r10        # i = 1
    leaq    -3(%r13), %rax
    cmplq   %r10, %rax
    jg      .Li_p2_start
    jmp     .Lpass2_end

.Li_p2_start:
.Li_p2:
    # r10 = i
    movq    %r10, %rax
    imulq   %rbp, %rax      # rax = i * n*n
    movq    %rax, %rcx      # save i*n*n

    movq    $1, %r11        # j = 1
    leaq    -3(%r13), %rax
    cmplq   %r11, %rax
    jg      .Lj_p2_start
    jmp     .Li_p2_end

.Lj_p2_start:
.Lj_p2:
    # r11 = j
    movq    %r11, %rax
    imulq   %r13, %rax      # rax = j*n
    addq    %rcx, %rax      # rax = i*n*n + j*n
    movq    %rax, %r8       # r8 = base offset for row (i,j)

    movq    $1, %r9         # k = 1
    leaq    -3(%r13), %rax
    cmplq   %r9, %rax
    jg      .Lk_p2_start
    jmp     .Lj_p2_end

.Lk_p2_start:
.Lk_p2:
    # r9 = k
    # Read from B (r15), write to A (r14)
    
    movq    %r8, %rax
    addq    %r9, %rax       # rax = idx

    # Load from B
    leaq    (%r15, %rax, 8), %rdx
    movsd   (%rdx), %xmm0        # xmm0 = B[idx]

    # idx - n*n
    movq    %r8, %rcx
    addq    %r9, %rcx
    subq    %rbp, %rcx
    leaq    (%r15, %rcx, 8), %rax
    movsd   (%rax), %xmm1        # xmm1 = B[idx - n*n]

    # idx + n*n
    movq    %r8, %rax
    addq    %r9, %rax
    addq    %rbp, %rax
    leaq    (%r15, %rax, 8), %rax
    movsd   (%rax), %xmm2        # xmm2 = B[idx + n*n]

    # idx - n
    movq    %r8, %rax
    addq    %r9, %rax
    subq    %r13, %rax
    leaq    (%r15, %rax, 8), %rax
    movsd   (%rax), %xmm3        # xmm3 = B[idx - n]

    # idx + n
    movq    %r8, %rax
    addq    %r9, %rax
    addq    %r13, %rax
    leaq    (%r15, %rax, 8), %rax
    movsd   (%rax), %xmm4        # xmm4 = B[idx + n]

    # idx - 1
    movq    %r8, %rax
    addq    %r9, %rax
    subq    $1, %rax
    leaq    (%r15, %rax, 8), %rax
    movsd   (%rax), %xmm5        # xmm5 = B[idx - 1]

    # idx + 1
    movq    %r8, %rax
    addq    %r9, %rax
    addq    $1, %rax
    leaq    (%r15, %rax, 8), %rax
    movsd   (%rax), %xmm6        # xmm6 = B[idx + 1]

    # Compute: result = 0.25*xmm0 + 0.125*(xmm1+xmm2+xmm3+xmm4+xmm5+xmm6)
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    movq    $0x3FC0000000000000, %rax
    movsd   %rax, %xmm7
    mulsd   %xmm7, %xmm1

    movq    $0x3FE0000000000000, %rax
    movsd   %rax, %xmm7
    mulsd   %xmm0, %xmm7

    addsd   %xmm1, %xmm7

    # Store to A[idx]
    movq    %r8, %rax
    addq    %r9, %rax
    leaq    (%r14, %rax, 8), %rax
    movsd   %xmm7, (%rax)

    # Next k
    addq    $1, %r9
    leaq    -3(%r13), %rax
    cmplq   %r9, %rax
    jg      .Lk_p2

    jmp     .Lj_p2_end

.Lj_p2_end:
    addq    $1, %r11
    leaq    -3(%r13), %rax
    cmplq   %r11, %rax
    jg      .Lj_p2

    jmp     .Li_p2_end

.Li_p2_end:
    addq    $1, %r10
    leaq    -3(%r13), %rax
    cmplq   %r10, %rax
    jg      .Li_p2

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
