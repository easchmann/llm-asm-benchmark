    .file   "jacobi2d.s"
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

    .section .rodata
    .align 8
Ldc_0p2:
    .double 0.2

    .section .text
jacobi2d:
    pushq   %rbx
    pushq   %r12

    movq    %rsi, %rbx        # rbx = n
    movq    %rdi, %r12        # r12 = tsteps (we'll use 2*tsteps in r12 later)
    # rdx = A, rcx = B initially

    # r12 = 2 * tsteps (number of half-steps)
    movq    %r12, %rax
    shlq    $1, %rax
    movq    %rax, %r12

    # Broadcast 0.2 into ymm15
    movsd   Ldc_0p2(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

    # Precompute 8*n in r11? No, we'll compute per row.
    # Actually, let's precompute 8*n for advancing rows.
    movq    %rbx, %rax
    shlq    $3, %rax
    movq    %rax, %r11        # r11 = 8 * n

    # n-2 in r10 for row loop bound
    movq    %rbx, %rax
    subq    $2, %rax
    movq    %rax, %r10        # r10 = n - 2

    # vector_end = 1 + ((n-2) & -4)
    movq    %rbx, %rax
    subq    $2, %rax
    andq    $-4, %rax
    leaq    1(%rax), %rax
    movq    %rax, %r9         # r9 = vector_end

Lhalf_loop:
    testq   %r12, %r12
    jle     Ldone

    # rdx = src base, rcx = dst base
    # i = 1
    movq    $1, %r8

Lrow_loop:
    cmpq    %r8, %r10         # i > n-2?
    jg      Lend_row_loop

    # Compute row offsets
    # src row i = rdx + 8*n*i
    # We'll use r13 for src row i, rbx for src row i-1, r14 for src row i+1, r15 for dst row i
    # But rbx is n. Let's use different registers.
    # Let me use: r13 = src_curr_row, r14 = src_prev_row, r15 = src_next_row, and compute dst inline or use rdi?
    # Actually, the plan says: r10 points at the source row i, rbx at source row i-1, r12 at source row i+1, r11 at the destination row i.
    # But r10 is n-2, rbx is n, r12 is half_steps, r11 is 8*n.
    # Let me use: r13 = src_curr, r14 = src_prev, r15 = src_next, and rdi for dst_curr.
    # But rdi is the first argument (tsteps) which we've consumed. rdi is now free.

    # src_curr = rdx + 8*n*i
    # 8*n*i = r11 * i
    movq    %r8, %rax
    imulq   %r11, %rax        # rax = 8*n*i
    leaq    (%rdx, %rax, 1), %r13   # r13 = src_curr
    leaq    (%rdx, %rax, 1), %r14
    subq    %r11, %r14        # r14 = src_prev
    leaq    (%rdx, %rax, 1), %r15
    addq    %r11, %r15        # r15 = src_next
    leaq    (%rcx, %rax, 1), %rdi   # rdi = dst_curr

    # Vector part: j from 1 while j < r9 (vector_end), step 4
    movq    $1, %rax          # rax = j = 1

Lvec_loop:
    cmpq    %rax, %r9         # j >= vector_end?
    jge     Lscalar_part

    # centre = src_curr + 8*j
    # left = src_curr + 8*j - 8
    # right = src_curr + 8*j + 8
    # row_i+1 = src_next + 8*j
    # row_i-1 = src_prev + 8*j

    vmovupd (%r13, %rax, 8), %ymm0   # centre
    vmovupd -8(%r13, %rax, 8), %ymm1 # left
    vmovupd 8(%r13, %rax, 8), %ymm2  # right
    vmovupd (%r15, %rax, 8), %ymm3   # src_next
    vmovupd (%r14, %rax, 8), %ymm4   # src_prev

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi, %rax, 8)

    addq    $4, %rax
    jmp     Lvec_loop

Lscalar_part:
    # j from r9 to n-2 (inclusive)
    # r9 is the start of scalar part (vector_end)
    movq    %r9, %rax         # rax = j = vector_end

Lscalar_loop:
    cmpq    %rax, %r10        # j > n-2?
    jg      Lend_row

    # centre
    movsd   (%r13, %rax, 8), %xmm0
    addsd   -8(%r13, %rax, 8), %xmm0
    addsd   8(%r13, %rax, 8), %xmm0
    addsd   (%r15, %rax, 8), %xmm0
    addsd   (%r14, %rax, 8), %xmm0
    mulsd   Ldc_0p2(%rip), %xmm0
    movsd   %xmm0, (%rdi, %rax, 8)

    addq    $1, %rax
    jmp     Lscalar_loop

Lend_row:
    addq    $1, %r8
    jmp     Lrow_loop

Lend_row_loop:
    # Swap src and dst
    xchgq   %rdx, %rcx

    decq    %r12
    jmp     Lhalf_loop

Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
