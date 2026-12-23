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
    # Let's verify:
    # At entry, rsp points to r (6th arg).
    # push %rbp: rsp becomes rbp. rbp now points to saved rbp. r is at rbp+8.
    # Correct.

    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A_base
    movq    %rcx, %r15        # r15 = s_base (save it before we use r15 as a temp)
    movq    %r8,  %rbx        # rbx = q_base
    movq    %r9,  %r11        # r11 = p_base (use r11 as a temp, it's caller saved but we don't call functions)
    movq    8(%rbp), %r10     # r10 = r_base

    # 1. Initialize s to 0
    # s_base is in %r15, m is in %r12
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
    # s_base is still in %r15

    # 2. Outer loop over rows i
    # n is in %r13
    # A_base is in %r14
    # q_base is in %rbx
    # p_base is in %r11
    # r_base is in %r10
    # m is in %r12
    # s_base is in %r15

    xorl    %r12d, %r12d      # i = 0

.Louter_loop:
    # 1. Compute q[i] = dot(A[i], p)
    # Accumulator in ymm0
    vpxor   %ymm0, %ymm0, %ymm0

    # Dot product inner loop
    # A_row_ptr = A_base + i * m * 8
    movq    %r12, %rax        # rax = i
    movq    %r13, %rdx        # rdx = m (temporarily)
    imulq   %rdx, %rax        # rax = i * m
    salq    $3, %rax          # rax = i * m * 8
    addq    %r14, %rax        # rax = A_row_ptr

    movq    %r12, %rcx        # rcx = m (for loop count)
    movq    %r11, %rdx        # rdx = p_ptr

    cmpq    $4, %rcx
    jl      .Ldot_tail

.Ldot_loop:
    vmovapd (%rax), %ymm1     # A[i][j..j+3]
    vmovapd (%rdx), %ymm2     # p[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3 # A * p
    vaddpd  %ymm3, %ymm0, %ymm0 # acc += A * p
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Ldot_loop

.Ldot_tail:
    testq   %rcx, %rcx
    jz      .Ldot_done

.Ldot_tail_loop:
    vmovsd  (%rax), %xmm1     # A[i][j]
    vmulsd  (%rdx), %xmm1, %xmm1 # A * p
    addsd   %xmm1, %xmm0, %xmm0 # acc += A * p
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ldot_tail_loop

.Ldot_done:
    # Horizontal sum of ymm0
    vextractf128 %xmm1, %ymm0, 1   # xmm1 = [d2, d3]
    vmovdqa      %xmm2, %ymm0      # xmm2 = [d0, d1]
    addpd        %xmm1, %xmm2, %xmm2 # xmm2 = [d0+d2, d1+d3]
    movhlps      %xmm1, %xmm2      # xmm1 = high 64 of xmm2
    addsd        %xmm1, %xmm2      # xmm2 = [d0+d1+d2+d3, ...]

    # Store to q[i]
    movq    %r12, %rax        # rax = i
    salq    $3, %rax          # rax = i * 8
    addq    %rbx, %rax        # rax = q + i * 8
    vmovsd  %xmm2, (%rax)     # Store result

    # 2. Update s[j] += r[i] * A[i][j]
    # Load r[i]
    movq    %r12, %rax        # rax = i
    salq    $3, %rax          # rax = i * 8
    addq    %r10, %rax        # rax = r + i * 8
    vmovsd  (%rax), %xmm1     # xmm1 = r[i]
    vbroadcastsd %xmm1, %ymm1 # ymm1 = [r[i], r[i], r[i], r[i]]

    # Recompute A_row_ptr
    movq    %r12, %rax        # rax = i
    movq    %r13, %rdx        # rdx = m (temporarily)
    imulq   %rdx, %rax        # rax = i * m
    salq    $3, %rax          # rax = i * m * 8
    addq    %r14, %rax        # rax = A_row_ptr

    movq    %r12, %rcx        # rcx = m
    movq    %r15, %rdx        # rdx = s_ptr

    cmpq    $4, %rcx
    jl      .Lsupdate_tail

.Lsupdate_loop:
    vmovapd (%rax), %ymm2     # A[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3 # r[i] * A[i][j..j+3]
    vmovapd (%rdx), %ymm4     # s[j..j+3]
    vaddpd  %ymm3, %ymm4, %ymm4 # s += r[i] * A
    vmovapd %ymm4, (%rdx)     # Store s
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lsupdate_loop

.Lsupdate_tail:
    testq   %rcx, %rcx
    jz      .Lsupdate_done

.Lsupdate_tail_loop:
    vmovsd  (%rax), %xmm2     # A[i][j]
    vmulsd  %xmm1, %xmm2, %xmm2 # r[i] * A[i][j]
    vmovsd  (%rdx), %xmm4     # s[j]
    addsd   %xmm2, %xmm4, %xmm4 # s[j] += r[i] * A[i][j]
    vmovsd  %xmm4, (%rdx)     # Store s[j]
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lsupdate_tail_loop

.Lsupdate_done:
    # End of inner updates for this row

    # Advance to next row
    incq    %r12              # i++
    cmpq    %r13, %r12
    jl      .Louter_loop

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg
