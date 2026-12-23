.globl bicg
.type bicg, @function
.size bicg, .-bicg

bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $128, %rsp

    # Save parameters
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # s
    movq    %r8,  %rbx          # q
    movq    %r9,  %r11          # p
    # r10 = r (caller-saved, no need to save)

    # Save YMM registers (unaligned to avoid alignment fault)
    vmovups %ymm0, 0(%rsp)
    vmovups %ymm1, 32(%rsp)
    vmovups %ymm2, 64(%rsp)
    vmovups %ymm3, 96(%rsp)

    # ===== Part 1: s = A^T * r =====
    # Zero s[0..m-1]
    xorl    %eax, %eax
    movq    %r12, %rcx
    movq    %r15, %rdx
.Lzero:
    movq    %rax, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lzero

    # for i = 0 to n-1:
    #     s[j] += A[i*m + j] * r[i]  for all j
    xorq    %rcx, %rcx
.Lp1_outer:
    cmpq    %r13, %rcx
    jge     .Lp1_done

    # Broadcast r[i] into ymm0
    movsd   (%r10, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Compute A row pointer: &A[i*m]
    movq    %rcx, %r8
    imulq   %r12, %r8, %r8
    leaq    (%r14, %r8, 8), %rax

    # Inner loop over j (vector, 8 at a time)
    xorq    %rdx, %rdx
    movq    %r12, %r8
.Lp1_vec:
    cmpq    $8, %r8
    jb      .Lp1_tail
    vmovupd (%rax, %rdx, 8), %ymm1
    vmovupd (%r15, %rdx, 8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r15, %rdx, 8)
    addq    $8, %rdx
    subq    $8, %r8
    jmp     .Lp1_vec

    # Scalar tail for remaining m % 8 elements
.Lp1_tail:
    testq   %r8, %r8
    jz      .Lp1_next
    movsd   (%rax, %rdx, 8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r15, %rdx, 8), %xmm1
    movsd   %xmm1, (%r15, %rdx, 8)
    addq    $1, %rdx
    decq    %r8
    jmp     .Lp1_tail
.Lp1_next:
    addq    $1, %rcx
    jmp     .Lp1_outer
.Lp1_done:

    # ===== Part 2: q = A * p =====
    # for i = 0 to n-1:
    #     q[i] = dot(A[i, :], p)
    xorq    %rcx, %rcx
.Lp2_outer:
    cmpq    %r13, %rcx
    jge     .Lp2_done

    vxorpd  %ymm0, %ymm0, %ymm0

    # A row pointer: &A[i*m]
    movq    %rcx, %r8
    imulq   %r12, %r8, %r8
    leaq    (%r14, %r8, 8), %rax

    # Inner loop over j (vector, 8 at a time)
    xorq    %rdx, %rdx
    movq    %r12, %r8
.Lp2_vec:
    cmpq    $8, %r8
    jb      .Lp2_tail
    vmovupd (%rax, %rdx, 8), %ymm1
    vmovupd (%r11, %rdx, 8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %rdx
    subq    $8, %r8
    jmp     .Lp2_vec

    # Scalar tail
.Lp2_tail:
    testq   %r8, %r8
    jz      .Lp2_reduce
    movsd   (%rax, %rdx, 8), %xmm1
    mulsd   (%r11, %rdx, 8), %xmm1
    addsd   %xmm1, %xmm0
    addq    $1, %rdx
    decq    %r8
    jmp     .Lp2_tail

    # Horizontal reduction: 8 doubles in ymm0 -> 1
.Lp2_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm1, %xmm0, %xmm0
    movhlps      %xmm0, %xmm1
    addpd        %xmm1, %xmm0
    movhlps      %xmm0, %xmm1
    addsd        %xmm1, %xmm0
    movsd        %xmm0, (%rbx, %rcx, 8)

    addq    $1, %rcx
    jmp     .Lp2_outer
.Lp2_done:

    # ===== Epilogue =====
    vmovups 0(%rsp), %ymm0
    vmovups 32(%rsp), %ymm1
    vmovups 64(%rsp), %ymm2
    vmovups 96(%rsp), %ymm3
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
