    .globl mvt
    .type mvt, @function

mvt:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # r12 = n
    # rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

    # ===== Part 1: x1[i] += sum_j A[i*n+j] * y_1[j] =====
    xor %rbx, %rbx
.L1_outer:
    cmp %r12, %rbx
    jge .L1_done

    # r14 = &A[i*n], r15 = y_1 (base, will advance)
    mov %rbx, %r13
    imul %r12, %r13
    lea (%r9, %r13, 8), %r14
    mov %rcx, %r15

    vxorpd %ymm0, %ymm0, %ymm0

    # Vector inner loop: 4 doubles per iteration
    mov %r12, %rax
    shr $2, %rax
.L1_vec:
    test %rax, %rax
    je .L1_hsum
    vmovupd (%r14), %ymm1
    vmulpd (%r15), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %r14
    add $32, %r15
    dec %rax
    jmp .L1_vec

    # Horizontal sum: ymm0 = [d0, d1, d2, d3] -> scalar sum in xmm0
.L1_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vhaddpd %xmm0, %xmm1, %xmm0
    movhlps %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Scalar tail: n%4 remaining elements, add to scalar xmm0
    mov %r12, %rax
    and $3, %rax
.L1_tail_loop:
    test %rax, %rax
    je .L1_store
    vmovsd (%r14), %xmm1
    vmulsd (%r15), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %r14
    add $8, %r15
    dec %rax
    jmp .L1_tail_loop

    # x1[i] += sum
.L1_store:
    vaddsd (%rsi, %rbx, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%rsi, %rbx, 8)
    inc %rbx
    jmp .L1_outer
.L1_done:

    # ===== Part 2: x2[i] += sum_j A[j*n+i] * y_2[j] =====
    xor %rbx, %rbx
.L2_outer:
    cmp %r12, %rbx
    jge .L2_done

    vxorpd %xmm0, %xmm0, %xmm0
    xor %rax, %rax
.L2_inner:
    cmp %r12, %rax
    jge .L2_store
    mov %rax, %r13
    imul %r12, %r13
    add %rbx, %r13
    vmovsd (%r9, %r13, 8), %xmm1
    vmulsd (%r8, %rax, 8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rax
    jmp .L2_inner
.L2_store:
    vaddsd (%rdx, %rbx, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx, %rbx, 8)
    inc %rbx
    jmp .L2_outer
.L2_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size mvt, .-mvt
