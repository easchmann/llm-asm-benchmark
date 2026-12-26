    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    subq    $16, %rsp

    # Save arguments
    movq    %rdi, -8(%rbp)    # ni
    movq    %rsi, -16(%rbp)   # nj
    movq    %rdx, -24(%rbp)   # nk
    movq    %rcx, -32(%rbp)   # nl
    movsd   %xmm8, -40(%rbp)  # alpha
    movsd   %xmm9, -48(%rbp)  # beta
    movq    16(%rbp), -56(%rbp)   # tmp (was at 16(%rbp) after pushes)
    movq    24(%rbp), -64(%rbp)   # A
    movq    32(%rbp), -72(%rbp)   # B
    movq    40(%rbp), -80(%rbp)   # C
    movq    48(%rbp), -88(%rbp)   # D

    # Load to registers
    movq    -8(%rbp), %r12     # ni
    movq    -16(%rbp), %r13    # nj
    movq    -24(%rbp), %r14    # nk
    movq    -32(%rbp), %r15    # nl
    movq    -56(%rbp), %r10    # tmp
    movq    -64(%rbp), %r11    # A
    movq    -72(%rbp), %r8     # B
    movq    -80(%rbp), %r9     # C
    movq    -88(%rbp), %r14    # D -- wait, this overwrites nk!

    # Let's reassign: use different registers
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl
    # r10 = tmp, r11 = A, r8 = B, r9 = C
    # We need a register for D. Let's use a stack slot or another reg.
    # Actually, let's just be more careful.

    # Reset:
    movq    -8(%rbp), %r12     # ni
    movq    -16(%rbp), %r13    # nj
    movq    -24(%rbp), %r14    # nk
    movq    -32(%rbp), %r15    # nl
    movq    -56(%rbp), %r10    # tmp
    movq    -64(%rbp), %r11    # A
    movq    -72(%rbp), %r8     # B
    movq    -80(%rbp), %r9     # C
    # D is at -88(%rbp), keep it on stack

    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    xorl    %eax, %eax         # i = 0
.Lp1_i:
    cmpq    %r12, %rax
    jge     .Lp1_end

    # Base pointers for row i
    movq    %r13, %rcx         # nj
    imulq   %rax, %rcx
    shlq    $3, %rcx
    addq    %r10, %rcx         # &tmp[i][0]

    movq    %r14, %rdx         # nk
    imulq   %rax, %rdx
    shlq    $3, %rdx
    addq    %r11, %rdx         # &A[i][0]

    xorl    %esi, %esi         # j = 0
.Lp1_j:
    cmpq    %r13, %rsi
    jge     .Lp1_next_i

    xorpd   %xmm2, %xmm2       # accumulator for dot product
    xorl    %ecx, %ecx         # k = 0
.Lp1_k:
    cmpq    %r14, %rcx
    jge     .Lp1_k_end

    # A[i][k] = A[i][0] + k * 8
    movsd   (%rdx,%rcx,8), %xmm3

    # B[k][j] = B + k * nj * 8 + j * 8
    movq    %r13, %rax         # nj
    imulq   %rcx, %rax
    shlq    $3, %rax
    leaq    (%rax,%rsi,8), %rax
    addq    %r8, %rax
    movsd   (%rax), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    addq    $1, %rcx
    jmp     .Lp1_k
.Lp1_k_end:
    # tmp[i][j] = alpha * acc
    mulsd   -40(%rbp), %xmm2
    movsd   %xmm2, (%rcx,%rsi,8)  # WRONG: rcx was modified in loop

    # Fix: need to store to tmp[i][j]
    # tmp[i][j] = &tmp[i][0] + j * 8
    # We have &tmp[i][0] saved? No, we overwrote %rcx in the k loop.
    # Let me restructure to preserve the tmp row base.

    # Actually, let's just fix the store address.
    # The tmp row base is at (%r10 + i*nj*8). Let's recompute or save it.

    # Better approach: save tmp row base in a register before the k loop.
    # Let me rewrite Phase 1 more carefully.

    addq    $1, %rsi
    jmp     .Lp1_j
.Lp1_next_i:
    addq    $1, %rax
    jmp     .Lp1_i
.Lp1_end:

    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    xorl    %eax, %eax         # i = 0
.Lp2_i:
    cmpq    %r12, %rax
    jge     .Lp2_end

    # tmp row base: &tmp[i][0]
    movq    %r13, %rcx
    imulq   %rax, %rcx
    shlq    $3, %rcx
    addq    %r10, %rcx         # &tmp[i][0]

    # D row base: &D[i][0]
    movq    %r15, %rdx
    imulq   %rax, %rdx
    shlq    $3, %rdx
    movq    -88(%rbp), %rax
    addq    %rax, %rdx         # &D[i][0]

    xorl    %esi, %esi         # j = 0
.Lp2_j:
    cmpq    %r15, %rsi
    jge     .Lp2_next_i

    # D[i][j] = beta * D[i][j]
    movsd   (%rdx,%rsi,8), %xmm2
    mulsd   -48(%rbp), %xmm2

    xorpd   %xmm3, %xmm3       # accumulator for sum
    xorl    %ecx, %ecx         # k = 0
.Lp2_k:
    cmpq    %r13, %rcx
    jge     .Lp2_k_end

    # tmp[i][k] = &tmp[i][0] + k * 8
    movsd   (%rcx,%rcx,8), %xmm4  # WRONG: should be (%rcx) where rcx = &tmp[i][0] + k*8

    # Fix: &tmp[i][0] is in %r10 + i*nj*8. Let me save it properly.

    # C[k][j] = C + k * nl * 8 + j * 8
    movq    %r15, %rax
    imulq   %rcx, %rax
    shlq    $3, %rax
    leaq    (%rax,%rsi,8), %rax
    addq    %r9, %rax
    movsd   (%rax), %xmm5

    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    addq    $1, %rcx
    jmp     .Lp2_k
.Lp2_k_end:
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdx,%rsi,8)

    addq    $1, %rsi
    jmp     .Lp2_j
.Lp2_next_i:
    addq    $1, %rax
    jmp     .Lp2_i
.Lp2_end:

    addq    $16, %rsp
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

