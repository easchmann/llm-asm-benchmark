.section .text
.globl bicg
.type bicg, @function

bicg:
    # Arguments (System V x86-64):
    # %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p, 8(%rsp) = r

    movq    8(%rsp), %r11        # r (7th arg, on stack at rsp+8)

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12           # m
    movq    %rsi, %r13           # n
    movq    %rdx, %r14           # A
    movq    %rcx, %r15           # s
    movq    %r8,  %r10           # q
    movq    %r9,  %rbx           # p

    # ---- Phase 1: Zero s[0..m-1] ----
    vpxor   %xmm0, %xmm0, %xmm0
    movq    %r15, %rax           # temp pointer to s
    movq    %r12, %rcx           # counter
.zero_s:
    cmpq    $2, %rcx
    jl      .zero_s_tail
    vmovups %xmm0, (%rax)
    addq    $16, %rax
    subq    $2, %rcx
    jmp     .zero_s
.zero_s_tail:
    testq   %rcx, %rcx
    jle     .phase2
    vmovsd  %xmm0, (%rax)

    # ---- Phase 2: Main computation ----
.phase2:
    movq    %r14, %r8            # A row pointer (start of current row)
    movq    %r11, %rcx           # r pointer
    movq    %r10, %rdx           # q pointer
    # %r13 = n (outer loop counter)

.outer_loop:
    testq   %r13, %r13
    jle     .done

    movq    %rbx, %r9            # p pointer (reset each row)
    movq    %r15, %rsi           # s pointer (reset each row)

    # Load r[i] and broadcast to all lanes
    vmovsd  (%rcx), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Initialize q accumulator to zero
    vpxor   %ymm2, %ymm2, %ymm2

    # Vector inner loop: process 4 doubles per iteration
    movq    %r12, %rax
    shrq    $2, %rax             # m / 4

.inner_vec:
    testq   %rax, %rax
    jle     .inner_tail
    vmovupd (%r8), %ymm0         # a[0..3] = A[row, j..j+3]
    vmovupd (%r9), %ymm1         # p[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm5  # a * p
    vaddpd  %ymm5, %ymm2, %ymm2  # q_acc += a * p
    vmulpd  %ymm4, %ymm0, %ymm5  # a * r_i
    vmovupd (%rsi), %ymm3        # s[j..j+3]
    vaddpd  %ymm5, %ymm3, %ymm3  # s += a * r_i
    vmovupd %ymm3, (%rsi)        # store updated s
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %rsi
    decq    %rax
    jmp     .inner_vec

    # Scalar tail: process remaining m%4 elements
.inner_tail:
    movq    %r12, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jle     .inner_done

    # Initialize scalar tail q accumulator
    vpxor   %xmm6, %xmm6, %xmm6

.inner_scalar:
    vmovsd  (%r8), %xmm0          # a = A[row, j]
    vmulsd  %xmm4, %xmm0, %xmm5   # a * r_i
    vmovsd  (%rsi), %xmm3         # load s[j]
    vaddsd  %xmm5, %xmm3, %xmm3   # s[j] += a * r_i
    vmovsd  %xmm3, (%rsi)         # store s[j]
    vmovsd  (%r9), %xmm3          # load p[j]
    vmulsd  %xmm0, %xmm3, %xmm5   # a * p[j]
    vaddsd  %xmm5, %xmm6, %xmm6   # tail_acc += a * p[j]
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %rsi
    decq    %rax
    testq   %rax, %rax
    jne     .inner_scalar

    # Add tail contributions to q accumulator
    vaddsd  %xmm6, %ymm2, %ymm2

    # Horizontal sum of q_acc (%ymm2) -> scalar, store to q[i]
.inner_done:
    vmovupd      %ymm2, %ymm5
    vextractf128 $1, %ymm5, %xmm1
    vaddpd       %xmm1, %xmm5, %xmm5    # xmm5 (lower) = [v0, v1, v2, v3]
    movhlps      %xmm5, %xmm1           # xmm1 = [v2, v3, v2, v3]
    vaddpd       %xmm1, %xmm5, %xmm5    # xmm5 = [v0+v2, v1+v3, _, _]
    vshufpd      $1, %xmm5, %xmm5, %xmm1  # xmm1[0] = v1+v3
    vaddsd       %xmm1, %xmm5, %xmm5    # xmm5[0] = (v0+v2)+(v1+v3) = total
    vmovsd       %xmm5, (%rdx)

    # Advance outer-loop pointers
    addq    $8, %rcx               # next r[i]
    addq    $8, %rdx               # next q[i]

    decq    %r13
    jmp     .outer_loop

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size bicg, .-bicg
