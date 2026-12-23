    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    # %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p
    # r is at 8(%rbp) (after push rbp, the 6th arg was at the old rsp, which is now rbp+8)
    
    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A_base
    movq    %rcx, %r15        # r15 = s_base
    movq    %r8,  %rbx        # rbx = q_base
    movq    %r9,  %r11        # r11 = p_base
    movq    8(%rbp), %r10     # r10 = r_base

    # 1. Initialize s to 0
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %r12, %rax        # rax = count
    movq    %r15, %rcx        # rcx = s_ptr
    cmpq    $4, %rax
    jl      .Linit_s_tail

.Linit_s_loop:
    vmovapd %ymm0, (%rcx)
    addq    $32, %rcx
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Linit_s_loop

.Linit_s_tail:
    testq   %rax, %rax
    jz      .Linit_s_done

.Linit_s_tail_loop:
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %rax
    jnz     .Linit_s_tail_loop

.Linit_s_done:

    # 2. Outer loop over rows i
    xorl    %r12d, %r12d      # i = 0

.Louter_loop:
    # 1. Compute q[i] = dot(A[i], p)
    vpxor   %ymm0, %ymm0, %ymm0

    # Dot product inner loop
    # A_row_ptr = A_base + i * m * 8
    movq    %r12, %rax        # rax = i
    movq    %r13, %rdx        # rdx = m
    imulq   %rdx, %rax        # rax = i * m
    salq    $3, %rax          # rax = i * m * 8
    addq    %r14, %rax        # rax = A_row_ptr

    movq    %r12, %rcx        # rcx = m
    movq    %r11, %rdx        # rdx = p_ptr

    cmpq    $4, %rcx
    jl      .Ldot_tail

.Ldot_loop:
    vmovapd (%rax), %ymm1
    vmovapd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Ldot_loop

.Ldot_tail:
    testq   %rcx, %rcx
    jz      .Ldot_done

.Ldot_tail_loop:
    vmovsd  (%rax), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    addsd   %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ldot_tail_loop

.Ldot_done:
    # Horizontal sum of ymm0
    vextractf128 %xmm1, %ymm0, 1
    vmovdqa      %ymm0, %xmm2
    addpd        %xmm1, %xmm2
    movhlps      %xmm2, %xmm1
    addsd        %xmm1, %xmm2

    # Store to q[i]
    movq    %r12, %rax
    salq    $3, %rax
    addq    %rbx, %rax
    vmovsd  %xmm2, (%rax)

    # 2. Update s[j] += r[i] * A[i][j]
    movq    %r12, %rax
    salq    $3, %rax
    addq    %r10, %rax
    vmovsd  (%rax), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Recompute A_row_ptr
    movq    %r12, %rax
    movq    %r13, %rdx
    imulq   %rdx, %rax
    salq    $3, %rax
    addq    %r14, %rax

    movq    %r12, %rcx
    movq    %r15, %rdx

    cmpq    $4, %rcx
    jl      .Lsupdate_tail

.Lsupdate_loop:
    vmovapd (%rax), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vmovapd (%rdx), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovapd %ymm4, (%rdx)
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lsupdate_loop

.Lsupdate_tail:
    testq   %rcx, %rcx
    jz      .Lsupdate_done

.Lsupdate_tail_loop:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rdx), %xmm4
    addsd   %xmm2, %xmm4
    vmovsd  %xmm4, (%rdx)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lsupdate_tail_loop

.Lsupdate_done:
    incq    %r12
    cmpq    %r13, %r12
    jl      .Louter_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg
