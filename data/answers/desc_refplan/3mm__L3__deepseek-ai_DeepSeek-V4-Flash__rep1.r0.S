    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # align stack to 16 bytes after pushes (6*8 = 48, +8 = 56)

    # Load stack arguments
    movq    80(%rsp), %rax    # A
    movq    88(%rsp), %r10    # B
    movq    96(%rsp), %rbx    # F
    movq    104(%rsp), %rcx   # C (already in rcx)
    movq    112(%rsp), %rdx   # D (already in rdx)
    movq    120(%rsp), %r11   # G

    # Save original arguments we need
    movq    %rsi, %r12        # nj
    movq    %rdx, %r13        # nk (but we overwrite rdx later)
    movq    %rcx, %r14        # nl
    movq    %r8, %r15         # nm

    # ------------------------------------------------
    # Product 1: E = A * B
    # E is ni x nj, A is ni x nk, B is nk x nj
    # rdi = ni, rsi = nj, rdx = nk, r9 = E
    pushq   %rax              # save A
    pushq   %r10              # save B
    pushq   %r11              # save G
    pushq   %rcx              # save C
    pushq   %rdx              # save D
    pushq   %r12              # save nj
    pushq   %r13              # save nk
    pushq   %r14              # save nl
    pushq   %r15              # save nm

    # Set up for E = A * B
    movq    %rdi, %rax        # ni
    movq    %rsi, %rbx        # nj
    movq    %rdx, %rcx        # nk
    movq    %r9, %rdx         # E
    movq    (%rsp), %r8       # A (from stack)
    movq    8(%rsp), %r9      # B (from stack)

    # p = rax (ni), q = rbx (nj), r = rcx (nk), X = rdx (E), Y = r8 (A), Z = r9 (B)
    call    product_loop

    # Restore original args for next product
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rdx
    popq    %rcx
    popq    %r11
    popq    %r10
    popq    %rax

    # ------------------------------------------------
    # Product 2: F = C * D
    # F is nj x nl, C is nj x nm, D is nm x nl
    pushq   %rax              # save A
    pushq   %r10              # save B
    pushq   %r11              # save G
    pushq   %r12              # save nj
    pushq   %r13              # save nk
    pushq   %r14              # save nl
    pushq   %r15              # save nm

    movq    %r12, %rax        # p = nj
    movq    %r14, %rbx        # q = nl
    movq    %r15, %rcx        # r = nm
    movq    %rbx, %rdx        # X = F
    movq    104(%rsp), %r8    # C
    movq    112(%rsp), %r9    # D

    call    product_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rax

    # ------------------------------------------------
    # Product 3: G = E * F
    # G is ni x nl, E is ni x nj, F is nj x nl
    pushq   %r12              # save nj
    pushq   %r13              # save nk
    pushq   %r14              # save nl
    pushq   %r15              # save nm

    movq    %rdi, %rax        # p = ni
    movq    %r14, %rbx        # q = nl
    movq    %r12, %rcx        # r = nj
    movq    %r11, %rdx        # X = G
    movq    %r9, %r8          # Y = E
    movq    %rbx, %r9         # Z = F

    call    product_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# ------------------------------------------------
# product_loop: computes X = Y * Z
# Arguments: rax = p, rbx = q, rcx = r, rdx = X, r8 = Y, r9 = Z
# Uses: rbp, r12, r13, r14, r15, r10, r11
product_loop:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rax, %rbp        # p
    movq    %rbx, %r12        # q
    movq    %rcx, %r13        # r
    movq    %rdx, %r14        # X
    movq    %r8, %r15         # Y
    movq    %r9, %rbx         # Z

    # r10 = q & -4 (vector count)
    movq    %r12, %r10
    andq    $-4, %r10

    # Zero X (ni rows)
    movq    %r14, %rax        # X pointer
    movq    %rbp, %rcx        # p
    xorl    %edx, %edx
.zero_outer:
    cmpq    %rdx, %rcx
    jge     .zero_done
    movq    %r12, %rsi        # q
    xorl    %edi, %edi
.zero_inner:
    cmpq    %rdi, %rsi
    jge     .zero_next_row
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%rdi,8)
    addq    $4, %rdi
    cmpq    %rdi, %rsi
    jg      .zero_inner
    # scalar tail
.zero_tail:
    movq    %rdi, %r11
    cmpq    %r12, %r11
    jge     .zero_next_row
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%r11,8)
    incq    %r11
    cmpq    %r12, %r11
    jl      .zero_tail
.zero_next_row:
    addq    %r12, %rax        # advance X row
    incq    %rdx
    cmpq    %rbp, %rdx
    jl      .zero_outer
.zero_done:

    # Main loop over rows of X
    movq    %r14, %rax        # X row pointer
    movq    %r15, %rbp        # Y row pointer
    movq    %rbp, %r11        # Y base
    xorl    %ebx, %ebx        # i = 0

.row_loop:
    cmpq    %r13, %rbx        # i vs r
    jge     .row_done

    # For each k: broadcast Y[i][k], accumulate
    xorl    %ecx, %ecx        # k = 0
.k_loop:
    cmpq    %rcx, %r13        # k vs r
    jge     .k_done

    # vbroadcastsd Y[i][k]
    vbroadcastsd (%rbp,%rcx,8), %ymm0

    # Vector part
    xorl    %edi, %edi        # j = 0
    movq    %rbx, %rsi        # Z row pointer
    imulq   %r12, %rsi
    addq    %rbx, %rsi        # Z + k*?
    # Actually need Z + k*q_row... Let's fix: Z is nk x q, so row k = Z + k*q
    # But we have r13 = r, so Z row k is rbx*q
    movq    %r9, %rdx         # Z base
    imulq   %r12, %rcx        # k*q
    addq    %rcx, %rdx        # Z + k*q
    # Now vector loop: j from 0 to r10
    movq    %r10, %rsi
    cmpq    $0, %rsi
    jle     .vector_done

.vector_loop:
    vmovupd (%rax,%rdi,8), %ymm1
    vmovupd (%rdx,%rdi,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rax,%rdi,8)
    addq    $4, %rdi
    cmpq    %rdi, %rsi
    jg      .vector_loop

.vector_done:
    # Scalar tail
    cmpq    %rdi, %r12
    jle     .scalar_done
.scalar_loop:
    vmovsd  (%rax,%rdi,8), %xmm1
    vmovsd  (%rdx,%rdi,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax,%rdi,8)
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .scalar_loop

.scalar_done:
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .k_loop
.k_done:

    # Next row
    addq    %r12, %rax        # advance X
    addq    %r13, %rbp        # advance Y (by r columns)
    incq    %rbx
    cmpq    %r13, %rbx
    jl      .row_loop

.row_done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
.size mm3, .-mm3
