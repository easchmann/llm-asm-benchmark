    .globl gemver
    .text
    .p2align 4
gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # System V AMD64 ABI:
    # rdi: n (long)
    # xmm0: alpha (double)
    # xmm1: beta (double)
    # rcx: A (double*)
    # r8:  u1 (const double*)
    # r9:  v1 (const double*)
    # [rsp+8]: u2
    # [rsp+16]: v2
    # [rsp+24]: w
    # [rsp+32]: x
    # [rsp+40]: y
    # [rsp+48]: z

    movsd   %xmm0, %xmm6   # Save alpha in callee-saved xmm6
    movsd   %xmm1, %xmm7   # Save beta in callee-saved xmm7

    # After 8 pushes (64 bytes), original [rsp] is now at [rsp+64]
    movq    64(%rsp), %r15 # u2
    movq    72(%rsp), %rbx # v2
    # We will load w, x, y, z when needed in phases 2 and 3

    movq    %rdi, %r10     # n in r10
    movq    %rcx, %r12     # A in r12
    movq    %r8,  %r13     # u1 in r13
    movq    %r9,  %r14     # v1 in r14

    # ---------- Phase 1: A = A + u1 v1^T + u2 v2^T ----------
    # A[i*n + j] += u1[i] * v1[j] + u2[i] * v2[j]

    movq    $0, %rax       # i = 0

.L1_outer:
    cmpq    %r10, %rax
    jge     .L1_done

    # Load u1[i] and u2[i], broadcast to YMM
    movsd   (%r13,%rax,8), %xmm0
    movsd   (%r15,%rax,8), %xmm1
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    # Calculate base address for A[i*n]: r12 + i * n * 8
    movq    %rax, %rcx
    imulq   %r10, %rcx         # rcx = i * n
    leaq    (,%rcx,8), %rcx    # rcx = i * n * 8
    leaq    (%r12,%rcx), %rcx  # rcx = &A[i*n]

    # Inner loop over j
    movq    $0, %r8            # j = 0

.L1_inner:
    cmpq    %r10, %r8
    jge     .L1_tail

    # Check if we can process 4 elements: j + 4 <= n
    leaq    4(%r8), %r11
    cmpq    %r10, %r11
    jae     .L1_tail

    leaq    (,%r8,8), %rsi     # rsi = j * 8

    vmovupd (%r14,%rsi), %ymm2  # v1[j..j+3]
    vmovupd (%rbx,%rsi), %ymm3  # v2[j..j+3]
    vmovupd (%rcx,%rsi), %ymm4  # A[i*n + j..j+3]

    vmulpd  %ymm0, %ymm2, %ymm2 # v1 * u1_i
    vmulpd  %ymm1, %ymm3, %ymm3 # v2 * u2_i
    vaddpd  %ymm2, %ymm3, %ymm3 # sum = v1*u1 + v2*u2
    vaddpd  %ymm3, %ymm4, %ymm4 # A += sum

    vmovupd %ymm4, (%rcx,%rsi)

    addq    $4, %r8
    jmp     .L1_inner

.L1_tail:
    # Scalar loop for remainder
    cmpq    %r10, %r8
    jge     .L1_next_i

    leaq    (,%r8,8), %rsi
    movsd   (%r14,%rsi), %xmm2
    movsd   (%rbx,%rsi), %xmm3
    movsd   (%rcx,%rsi), %xmm4

    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rcx,%rsi)

    addq    $1, %r8
    jmp     .L1_tail

.L1_next_i:
    addq    $1, %rax
    jmp     .L1_outer

.L1_done:

    # ---------- Phase 2: x = x + beta * A^T * y + z ----------
    # x[i] += beta * sum_k(A[k*n + i] * y[k]) + z[i]
    # Vectorize over i (chunks of 4)

    movq    88(%rsp), %rbx   # x
    movq    96(%rsp), %r8    # y
    movq    104(%rsp), %r9   # z

    movq    $0, %rax         # i_chunk = 0

.L2_outer:
    cmpq    %r10, %rax
    jge     .L2_done

    # Check if we have 4 elements: i_chunk + 4 <= n
    leaq    4(%rax), %rcx
    cmpq    %r10, %rcx
    jae     .L2_tail

    vzeroall %ymm0           # Accumulator for dot products
    leaq    (,%rax,8), %rsi  # rsi = i_chunk * 8 (offset for columns i..i+3)

    movq    $0, %rcx         # k = 0
.L2_inner:
    cmpq    %r10, %rcx
    jge     .L2_finish_vec

    movsd   (%r8,%rcx,8), %xmm1   # y[k]
    vbroadcastsd %xmm1, %ymm1

    # Address A[k*n + i_chunk]: r12 + k*n*8 + i_chunk*8
    movq    %rcx, %rdx
    imulq   %r10, %rdx            # dxd = k * n
    leaq    (,%rdx,8), %rdx       # rdx = k * n * 8
    leaq    (%r12,%rdx,%rsi), %rdx # rdx = &A[k*n + i_chunk]

    vmovupd (%rdx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0 # acc += y[k] * A[k, i_vec]

    addq    $1, %rcx
    jmp     .L2_inner

.L2_finish_vec:
    vmovupd (%r9,%rsi), %ymm1     # z[i..i+3]
    vmulpd  %ymm7, %ymm0, %ymm0   # beta * dot
    vaddpd  %ymm1, %ymm0, %ymm0   # + z
    vmovupd (%rbx,%rsi), %ymm1    # x[i..i+3]
    vaddpd  %ymm0, %ymm1, %ymm1   # x += ...
    vmovupd %ymm1, (%rbx,%rsi)

    addq    $4, %rax
    jmp     .L2_outer

.L2_tail:
    # Scalar handling for remaining i
    cmpq    %r10, %rax
    jge     .L2_done

    vzeroupper
    leaq    (,%rax,8), %rsi

    movq    $0, %rcx
.L2_tail_inner:
    cmpq    %r10, %rcx
    jge     .L2_tail_finish

    movsd   (%r8,%rcx,8), %xmm1

    movq    %rcx, %rdx
    imulq   %r10, %rdx
    leaq    (,%rdx,8), %rdx
    leaq    (%r12,%rdx,%rsi), %rdx
    movsd   (%rdx), %xmm2

    vfmaddsd %xmm2, %xmm1, %xmm0

    addq    $1, %rcx
    jmp     .L2_tail_inner

.L2_tail_finish:
    movsd   (%r9,%rsi), %xmm1
    mulsd   %xmm7, %xmm0, %xmm0
    addsd   %xmm1, %xmm0, %xmm0
    movsd   (%rbx,%rsi), %xmm1
    addsd   %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%rbx,%rsi)

    addq    $1, %rax
    jmp     .L2_tail

.L2_done:

    # ---------- Phase 3: w = w + alpha * A * x ----------
    # w[i] += alpha * sum_j(A[i*n + j] * x[j])

    movq    80(%rsp), %r11     # w

    movq    $0, %rax           # i = 0
.L3_outer:
    cmpq    %r10, %rax
    jge     .L3_done

    # Base address for A[i*n]: r12 + i*n*8
    movq    %rax, %rdx
    imulq   %r10, %rdx
    leaq    (,%rdx,8), %rdx
    leaq    (%r12,%rdx), %rdx

    vzeroall %ymm0             # Accumulator
    movq    $0, %rcx           # j = 0

.L3_inner:
    cmpq    %r10, %rcx
    jge     .L3_tail
    leaq    4(%rcx), %r8
    cmpq    %r10, %r8
    jge     .L3_tail

    leaq    (,%rcx,8), %rsi
    vmovupd (%rdx,%rsi), %ymm1 # A[i*n + j..j+3]
    vmovupd (%rbx,%rsi), %ymm2 # x[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %rcx
    jmp     .L3_inner

.L3_tail:
    cmpq    %r10, %rcx
    jge     .L3_finish
    leaq    (,%rcx,8), %rsi
    movsd   (%rdx,%rsi), %xmm1
    movsd   (%rbx,%rsi), %xmm2
    vfmaddsd %xmm2, %xmm1, %xmm0
    addq    $1, %rcx
    jmp     .L3_tail

.L3_finish:
    # Reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vzeroupper
    # Sum elements of xmm0 (lower 128 bits of ymm0)
    # xmm0 has 4 doubles. We need to sum them.
    # Use vhaddpd
    vpermilpd $0x55, %xmm0, %xmm2  # swap pairs: [a2, a0, a3, a1] -> no, vpermilpd with 0x55 swaps lane 0 and 1
    # Let's do it differently:
    # xmm0: [a0, a1, a2, a3]
    # xmm1: [b0, b1, b2, b3]
    # vaddpd xmm0, xmm1 -> [a0+b0, a1+b1, a2+b2, a3+b3]
    vaddpd %xmm0, %xmm1, %xmm0
    # Now xmm0: [s0, s1, s2, s3]
    # vhaddpd xmm0, xmm0 -> [s0+s1, s2+s3, ...]
    vhaddpd %xmm0, %xmm0, %xmm0
    # Now xmm0: [t0, t1, ...] where t0 = s0+s1, t1 = s2+s3
    # vhaddpd xmm0, xmm0 -> [t0+t1, ...]
    vhaddpd %xmm0, %xmm0, %xmm0
    # Now xmm0[0] is the total sum

    leaq    (,%rax,8), %rsi
    mulsd   %xmm6, %xmm0, %xmm0
    movsd   (%r11,%rsi), %xmm1
    addsd   %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r11,%rsi)

    addq    $1, %rax
    jmp     .L3_outer

.L3_done:

    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
