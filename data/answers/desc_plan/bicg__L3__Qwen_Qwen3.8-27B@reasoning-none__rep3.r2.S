.text
.globl bicg
.type bicg, @function

bicg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # On entry:
    # %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p
    # 7th argument (r) is at [%rsp+8] on entry (after return address)
    # After pushing 6 registers (48 bytes), original %rsp is at [%rsp+48]
    # So r is at [%rsp+48+8] = [%rsp+56]
    movq    56(%rsp), %r10     # r pointer
    movq    %rdi, %rbx         # m
    movq    %rsi, %r12         # n
    movq    %rdx, %r13         # A
    movq    %rcx, %r14         # s
    movq    %r8,  %r15         # q
    # %r9 = p

    # Phase 1: q = A * p
    # q[i] = sum_{j=0}^{m-1} A[i*m+j] * p[j]
    xorl    %ebp, %ebp         # i = 0
    testq   %r12, %r12
    je      .Lphase2_start

.Lq_outer:
    # row_base = A + i*m*8
    imulq   %rbx, %rbp, %r11
    leaq    (%r13, %r11, 8), %r11
    # r11 now points to start of row i
    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator = 0
    xorl    %esi, %esi          # j = 0

.Lq_inner:
    # Check if we can process 4 more elements
    movq    %rsi, %rax
    addq    $4, %rax
    cmpq    %rbx, %rax
    jg      .Lq_tail

    vmovupd (%r11, %rsi, 8), %ymm1
    vmovupd (%r9, %rsi, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0
    addq    $4, %rsi
    jmp     .Lq_inner

.Lq_tail:
    # Handle remaining 0-3 elements
    # %rsi = current j, %rbx = m
    vxorpd  %xmm4, %xmm4, %xmm4
    movq    %rsi, %rdx

.Lq_tail_loop:
    cmpq    %rbx, %rdx
    je      .Lq_hsum
    movsd   (%r11, %rdx, 8), %xmm2
    movsd   (%r9, %rdx, 8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm4
    addq    $1, %rdx
    jmp     .Lq_tail_loop

.Lq_hsum:
    # Horizontal sum of ymm0: sum of all 4 elements
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    vpshufd $0x4e, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    # xmm1[0] = sum of ymm0
    # Add tail sum
    vaddsd  %xmm4, %xmm1, %xmm1

    # Store to q[i]
    movsd   %xmm1, (%r15, %rbp, 8)
    addq    $1, %rbp
    cmpq    %r12, %rbp
    jl      .Lq_outer

.Lphase2_start:
    # Phase 2: s = A^T * r
    # s[j] = sum_{i=0}^{n-1} A[i*m+j] * r[i]
    # Initialize s[0..m-1] = 0
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %esi, %esi

.Lzero_s:
    movq    %rsi, %rax
    addq    $4, %rax
    cmpq    %rbx, %rax
    jg      .Lzero_s_tail
    vmovupd %ymm0, (%r14, %rsi, 8)
    addq    $4, %rsi
    jmp     .Lzero_s

.Lzero_s_tail:
    cmpq    %rbx, %rsi
    je      .Ls_outer_start
    movsd   %xmm0, (%r14, %rsi, 8)
    addq    $1, %rsi
    cmpq    %rbx, %rsi
    jne     .Lzero_s_tail

.Ls_outer_start:
    xorl    %ebp, %ebp         # i = 0
    testq   %r12, %r12
    je      .Lepilogue

.Ls_outer:
    # r_i = r[i]
    movsd   (%r10, %rbp, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    # Row base
    imulq   %rbx, %rbp, %r11
    leaq    (%r13, %r11, 8), %r11
    xorl    %esi, %esi

.Ls_inner:
    movq    %rsi, %rax
    addq    $4, %rax
    cmpq    %rbx, %rax
    jg      .Ls_tail

    vmovupd (%r11, %rsi, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r14, %rsi, 8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r14, %rsi, 8)
    addq    $4, %rsi
    jmp     .Ls_inner

.Ls_tail:
    cmpq    %rbx, %rsi
    je      .Ls_next_row
    movsd   (%r11, %rsi, 8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%r14, %rsi, 8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r14, %rsi, 8)
    addq    $1, %rsi
    cmpq    %rbx, %rsi
    jne     .Ls_tail

.Ls_next_row:
    addq    $1, %rbp
    cmpq    %r12, %rbp
    jl      .Ls_outer

.Lepilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
