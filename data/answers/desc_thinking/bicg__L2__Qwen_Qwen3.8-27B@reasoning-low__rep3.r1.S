.globl bicg
.type bicg, @function
.size bicg, .-bicg

bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $160, %rsp

    # Save parameters
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # s
    movq    %r8,  %rbx          # q
    movq    %r9,  %rbp          # p
    movq    %r10, 128(%rsp)     # r

    # Save YMM registers
    vmovdqa %ymm0, 0(%rsp)
    vmovdqa %ymm1, 32(%rsp)
    vmovdqa %ymm2, 64(%rsp)
    vmovdqa %ymm3, 96(%rsp)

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
    #     for j = 0 to m-1:
    #         s[j] += A[i*m + j] * r[i]
    xorq    %rcx, %rcx
.Lp1_outer:
    cmpq    %r13, %rcx
    jge     .Lp1_done

    # Broadcast r[i] into ymm0
    movq    128(%rsp), %r10
    movsd   (%r10, %rcx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Compute A row start: &A[i*m]
    imulq   %r12, %rcx, %r11
    leaq    (%r14, %r11, 8), %rax

    # Inner loop over j (vector, 8 at a time)
    xorq    %rdx, %rdx
.Lp1_vec:
    movq    %r12, %r8
    subq    %rdx, %r8
    cmpq    $8, %r8
    jb      .Lp1_tail
    vmovupd (%rax, %rdx, 8), %ymm1
    vmovupd (%r15, %rdx, 8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r15, %rdx, 8)
    addq    $8, %rdx
    jmp     .Lp1_vec

    # Scalar tail for m % 8 remaining elements
.Lp1_tail:
    cmpq    %r12, %rdx
    jge     .Lp1_next
    movsd   (%rax, %rdx, 8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r15, %rdx, 8), %xmm1
    movsd   %xmm1, (%r15, %rdx, 8)
    addq    $1, %rdx
    jmp     .Lp1_tail
.Lp1_next:
    addq    $1, %rcx
    jmp     .Lp1_outer
.Lp1_done:

    # ===== Part 2: q = A * p =====
    # for i = 0 to n-1:
    #     q[i] = dot(A[i][0..m-1], p[0..m-1])
    xorq    %rcx, %rcx
.Lp2_outer:
    cmpq    %r13, %rcx
    jge     .Lp2_done

    vxorpd  %ymm0, %ymm0, %ymm0

    # A row start
    imulq   %r12, %rcx, %r11
    leaq    (%r14, %r11, 8), %rax

    # Inner loop over j (vector, 8 at a time)
    xorq    %rdx, %rdx
.Lp2_vec:
    movq    %r12, %r8
    subq    %rdx, %r8
    cmpq    $8, %r8
    jb      .Lp2_tail
    vmovupd (%rax, %rdx, 8), %ymm1
    vmovupd (%rbp, %rdx, 8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %rdx
    jmp     .Lp2_vec

    # Scalar tail
.Lp2_tail:
    cmpq    %r12, %rdx
    jge     .Lp2_reduce
    movsd   (%rax, %rdx, 8), %xmm1
    mulsd   (%rbp, %rdx, 8), %xmm1
    addsd   %xmm1, %xmm0
    addq    $1, %rdx
    jmp     .Lp2_tail

    # Horizontal reduction of ymm0 (8 doubles -> 1)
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
    vmovdqa 0(%rsp), %ymm0
    vmovdqa 32(%rsp), %ymm1
    vmovdqa 64(%rsp), %ymm2
    vmovdqa 96(%rsp), %ymm3
    addq    $160, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
