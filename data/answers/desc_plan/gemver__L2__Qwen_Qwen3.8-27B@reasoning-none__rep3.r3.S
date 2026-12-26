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

    # alpha in %rsi, beta in %rdx (as pointers to doubles, or already loaded?)
    # Actually, alpha and beta are passed as doubles in %xmm0 and %xmm1 per System V.
    # Wait, let me re-check the calling convention for doubles.
    # System V AMD64 ABI:
    #   rdi: n
    #   rsi: (if alpha is a double, it should be in xmm0? No, integers/pointers in registers, floats in xmm)
    #   Let's re-read the arguments.
    #   n (long), alpha (double), beta (double), A (ptr), u1 (ptr), v1 (ptr), u2 (ptr), v2 (ptr), w (ptr), x (ptr), y (ptr), z (ptr)
    #   Register allocation for integer/pointer args:
    #   rdi: n
    #   rsi: ?
    #   rdx: ?
    #   rcx: A
    #   r8:  u1
    #   r9:  v1
    #   stack[0]: u2
    #   stack[1]: v2
    #   stack[2]: w
    #   stack[3]: x
    #   stack[4]: y
    #   stack[5]: z
    #   Floating point args:
    #   xmm0: alpha
    #   xmm1: beta
    #   So %rsi and %rdx might contain parts of alpha/beta if they were passed as integers, but here they are doubles.
    #   The previous code assumed alpha/beta were in %rsi/%rdx as 64-bit values to be moved to xmm. That was wrong if they are passed in XMM.
    #   Let's assume standard ABI: alpha in %xmm0, beta in %xmm1.

    movsd   %xmm0, %xmm6   # Save alpha
    movsd   %xmm1, %xmm7   # Save beta

    # Pointers:
    # rdi: n
    # rcx: A
    # r8:  u1
    # r9:  v1
    # stack[0]: u2
    # stack[1]: v2
    # stack[2]: w
    # stack[3]: x
    # stack[4]: y
    # stack[5]: z

    movq    %rdi, %r10     # n in r10
    movq    %rcx, %r12     # A in r12
    movq    %r8,  %r13     # u1 in r13
    movq    %r9,  %r14     # v1 in r14

    # Load stack args into registers
    # Note: %rsp points to u2 after pushes.
    # Original %rsp (before function) + 0 = u2?
    # Let's trace:
    # Call gemver(n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z)
    # Args on stack: u2, v2, w, x, y, z
    # At function entry, %rsp points to u2.
    # After 8 pushes (64 bytes), %rsp is 64 bytes lower.
    # So u2 is at 64(%rsp), v2 at 72(%rsp), w at 80(%rsp), x at 88(%rsp), y at 96(%rsp), z at 104(%rsp).

    movq    64(%rsp), %r15 # u2
    movq    72(%rsp), %rbx # v2
    movq    80(%rsp), %r11 # w (save in r11, caller saved but we pushed r11? No, I pushed r10, r11. Wait.
    # I pushed rbp, rbx, r12, r13, r14, r15, r10, r11. That's 8 pushes = 64 bytes.
    # So the original stack args are at offsets 64..104 from current %rsp.
    # Let's use r11 for w? No, I need w in phase 3.
    # Let's just load them into appropriate registers for each phase.

    # ---------- Phase 1: A = A + u1 v1^T + u2 v2^T ----------
    # A[i*n + j] += u1[i] * v1[j] + u2[i] * v2[j]
    # Loop i from 0 to n-1
    #   Loop j from 0 to n-1 (vectorized)

    movq    $0, %rax       # i

.L1_outer:
    cmpq    %r10, %rax
    jge     .L1_done

    # Load u1[i] and u2[i]
    movsd   (%r13,%rax,8), %xmm0
    movsd   (%r15,%rax,8), %xmm1
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    # Calculate base address for A[i*n]
    leaq    (,%rax,8), %rdx  # rdx = i * 8? No, need i * n * 8
    movq    %r10, %rcx
    imulq   %rdx, %rcx       # rcx = i * n
    leaq    (,%rcx,8), %rdx  # rdx = i * n * 8
    leaq    (%r12,%rdx), %rdx # rdx = A + i*n*8 (base of row i)

    # Loop j
    movq    $0, %r8          # j

.L1_inner:
    cmpq    %r10, %r8
    jge     .L1_tail

    # Check if we can process 4 elements
    leaq    (,%r10,8), %rcx  # rcx = n*8 (size in bytes)
    subq    %r8,8, %rcx      # rcx = (n - j) * 8? No.
    # Better: compare r8 + 4 <= n
    cmpq    %r10, %r8
    jae     .L1_tail
    leaq    4(%r8), %rcx
    cmpq    %r10, %rcx
    jge     .L1_tail

    # Process 4 elements
    leaq    (,%r8,8), %rsi   # rsi = j * 8

    vmovupd (%r14,%rsi), %ymm2  # v1[j..j+3]
    vmovupd (%rbx,%rsi), %ymm3  # v2[j..j+3]
    vmovupd (%rdx,%rsi), %ymm4  # A[i*n + j..j+3]

    vmulpd  %ymm0, %ymm2, %ymm2 # v1 * u1_i
    vmulpd  %ymm1, %ymm3, %ymm3 # v2 * u2_i
    vaddpd  %ymm2, %ymm3, %ymm3 # sum
    vaddpd  %ymm3, %ymm4, %ymm4 # A += sum

    vmovupd %ymm4, (%rdx,%rsi)

    addq    $4, %r8
    jmp     .L1_inner

.L1_tail:
    # Scalar loop for remainder
    cmpq    %r10, %r8
    jge     .L1_next_i

    leaq    (,%r8,8), %rsi
    movsd   (%r14,%rsi), %xmm2
    movsd   (%rbx,%rsi), %xmm3
    movsd   (%rdx,%rsi), %xmm4

    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdx,%rsi)

    addq    $1, %r8
    jmp     .L1_tail

.L1_next_i:
    addq    $1, %rax
    jmp     .L1_outer

.L1_done:

    # ---------- Phase 2: x = x + beta * A^T * y + z ----------
    # x[i] += beta * sum_k(A[k*n + i] * y[k]) + z[i]
    # Vectorize over i (chunks of 4)
    # Load pointers for this phase
    movq    88(%rsp), %rbx   # x
    movq    96(%rsp), %r8    # y
    movq    104(%rsp), %r9   # z

    movq    $0, %rax         # i_chunk (start of chunk)

.L2_outer:
    cmpq    %r10, %rax
    jge     .L2_done

    # Check if we have 4 elements
    leaq    4(%rax), %rcx
    cmpq    %r10, %rcx
    jae     .L2_tail

    vzeroall %ymm0           # Accumulator for dot products
    leaq    (,%rax,8), %rsi  # rsi = i_chunk * 8 (offset for columns i..i+3)

    movq    $0, %rcx         # k
.L2_inner:
    cmpq    %r10, %rcx
    jge     .L2_finish_vec

    movsd   (%r8,%rcx,8), %xmm1   # y[k]
    vbroadcastsd %xmm1, %ymm1

    # Address A[k*n + i_chunk]
    movq    %rcx, %rdx
    imulq   %r10, %rdx            # k * n
    leaq    (,%rdx,8), %rdx       # k * n * 8
    leaq    (%r12,%rdx,%rsi), %rdx # A + k*n*8 + i_chunk*8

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

    vzeroall %xmm0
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

    vfmaddsd %xmm1, %xmm2, %xmm0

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
    # Loop i, inner loop j (vectorized)

    movq    80(%rsp), %r11     # w

    movq    $0, %rax           # i
.L3_outer:
    cmpq    %r10, %rax
    jge     .L3_done

    # Base address for A[i*n]
    leaq    (,%rax,8), %rdx
    movq    %r10, %rcx
    imulq   %rdx, %rcx
    leaq    (,%rcx,8), %rdx
    leaq    (%r12,%rdx), %rdx

    vzeroall %ymm0             # Accumulator
    movq    $0, %rcx           # j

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
    vfmaddsd %xmm1, %xmm2, %xmm0
    addq    $1, %rcx
    jmp     .L3_tail

.L3_finish:
    # Reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    movlpd    %xmm0, %xmm0
    vhaddpd   %xmm0, %xmm1, %xmm0
    vhaddpd   %xmm0, %xmm0, %xmm0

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
