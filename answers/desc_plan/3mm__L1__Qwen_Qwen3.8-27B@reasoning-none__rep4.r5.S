	.text
	.globl mm3
	.type mm3, @function

mm3:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r9

    subq    $48, %rsp
    # Stack layout (relative to current %rsp):
    #  0: ni
    #  8: nj
    # 16: nk
    # 24: nl
    # 32: nm
    # 40: E
    # 48: A  (from original stack arg 7)
    # 56: B  (from original stack arg 8)
    # 64: F  (from original stack arg 9)
    # 72: C  (from original stack arg 10)
    # 80: D  (from original stack arg 11)
    # 88: G  (from original stack arg 12)
    
    # Original rsp = current rsp + 48 + 56 (5*8 pushes + 3 pushes of r9,r10,r11 = 8 pushes total = 64) + 48
    # Wait: 5 pushes (rbx,r12,r13,r14,r15) = 40, then 3 more (r10,r11,r9) = 24, total pushes = 64
    # subq $48
    # So original_rsp = rsp + 48 + 64 = rsp + 112
    # Stack args start at original_rsp + 8 = rsp + 120
    # A at rsp+120, B at rsp+128, F at rsp+136, C at rsp+144, D at rsp+152, G at rsp+160
    
    movq    %rdi, 0(%rsp)       # ni
    movq    %rsi, 8(%rsp)       # nj
    movq    %rdx, 16(%rsp)      # nk
    movq    %rcx, 24(%rsp)      # nl
    movq    %r8,  32(%rsp)      # nm
    movq    %r9,  40(%rsp)      # E
    
    movq    120(%rsp), 48(%rsp) # A
    movq    128(%rsp), 56(%rsp) # B
    movq    136(%rsp), 64(%rsp) # F
    movq    144(%rsp), 72(%rsp) # C
    movq    152(%rsp), 80(%rsp) # D
    movq    160(%rsp), 88(%rsp) # G

    # Phase 1: E = A * B
    # E is ni x nj, A is ni x nk, B is nk x nj
    movq    0(%rsp), %rbx       # ni
    movq    16(%rsp), %r10      # nk
    movq    48(%rsp), %r11      # A
    movq    56(%rsp), %r9       # B
    movq    40(%rsp), %r12      # E
    movq    8(%rsp), %r13       # nj (for stride)

    xorl    %ecx, %ecx          # i = 0
.Lp1_i:
    cmpq    %rbx, %rcx
    jge     .Lp1_done_i
    # A_row_base = A + i * nk * 8
    movq    %rcx, %rax
    imulq   %r10, %rax          # i * nk
    salq    $3, %rax            # * 8
    addq    %r11, %rax          # A + i*nk*8
    movq    %rax, %r14          # r14 = A_row_base

    # E_row_base = E + i * nj * 8
    movq    %rcx, %rax
    imulq   %r13, %rax          # i * nj
    salq    $3, %rax            # * 8
    addq    %r12, %rax          # E + i*nj*8
    movq    %rax, %r15          # r15 = E_row_base

    xorl    %esi, %esi          # j = 0
.Lp1_j:
    cmpq    %r13, %rsi
    jge     .Lp1_next_i

    # For element E[i][j], compute sum over k of A[i][k] * B[k][j]
    # A[i][k] = A_row_base + k*8
    # B[k][j] = B + k*nj*8 + j*8

    # B_col_base = B + j * 8
    movq    %rsi, %rax
    salq    $3, %rax            # j * 8
    addq    %r9, %rax           # B + j*8
    movq    %rax, %rax          # temporary, rax = B + j*8

    # stride for B is nj * 8
    movq    %r13, %r8
    salq    $3, %r8             # r8 = nj*8

    xorl    %edx, %edx          # k = 0
    xorps   %xmm0, %xmm0        # sum = 0.0

.Lp1_k:
    cmpq    %r10, %rdx
    jge     .Lp1_k_done

    # A[i][k]
    movq    %rdx, %rax
    salq    $3, %rax
    addq    %r14, %rax          # A_row_base + k*8
    movsd   (%rax), %xmm1

    # B[k][j] = (B + j*8) + k * (nj*8)
    movq    %rdx, %rax
    imulq   %r8, %rax           # k * (nj*8)
    addq    %rax, %rax          # No, that's wrong. We need B_col_base + k*(nj*8)
    # Let me redo: B_col_base was in a temp. Let me use a different approach.
    # Actually, let's compute B[k][j] address directly:
    # B + k*nj + j, in bytes: B + (k*nj + j)*8
    # = B + k*nj*8 + j*8
    # We have r8 = nj*8
    movq    %rdx, %rax
    imulq   %r8, %rax           # k * (nj*8)
    addq    %r9, %rax           # B + k*(nj*8)
    # Now add j*8
    movq    %rsi, %r11          # reuse r11 temporarily (it was A base, but we saved it)
    salq    $3, %r11            # j*8
    addq    %r11, %rax          # B + k*(nj*8) + j*8
    mulsd   (%rax), %xmm1       # xmm1 = A[i][k] * B[k][j]
    
    addsd   %xmm1, %xmm0        # sum += A[i][k] * B[k][j]
    
    addl    $1, %edx
    jmp     .Lp1_k

.Lp1_k_done:
    # Store E[i][j] = r15 + j*8
    movq    %rsi, %rax
    salq    $3, %rax
    addq    %r15, %rax
    movsd   %xmm0, (%rax)

    addl    $1, %esi
    jmp     .Lp1_j

.Lp1_next_i:
    addl    $1, %rcx
    jmp     .Lp1_i

.Lp1_done_i:
    # Phase 2: F = C * D
    # F is nj x nl, C is nj x nm, D is nm x nl
    movq    8(%rsp), %rbx       # nj (rows of F, rows of C)
    movq    32(%rsp), %r10      # nm (cols of C, rows of D)
    movq    72(%rsp), %r11      # C
    movq    80(%rsp), %r9       # D
    movq    64(%rsp), %r12      # F
    movq    24(%rsp), %r13      # nl (cols of F, cols of D)

    xorl    %ecx, %ecx          # i = 0 (over nj)
.Lp2_i:
    cmpq    %rbx, %rcx
    jge     .Lp2_done_i

    # C_row_base = C + i * nm * 8
    movq    %rcx, %rax
    imulq   %r10, %rax
    salq    $3, %rax
    addq    %r11, %rax
    movq    %rax, %r14          # C_row_base

    # F_row_base = F + i * nl * 8
    movq    %rcx, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r12, %rax
    movq    %rax, %r15          # F_row_base

    xorl    %esi, %esi          # j = 0 (over nl)
.Lp2_j:
    cmpq    %r13, %rsi
    jge     .Lp2_next_i

    # D_col_base = D + j * 8
    # stride for D is nl * 8
    movq    %r13, %r8
    salq    $3, %r8             # r8 = nl*8

    xorl    %edx, %edx          # k = 0
    xorps   %xmm0, %xmm0        # sum = 0.0

.Lp2_k:
    cmpq    %r10, %rdx
    jge     .Lp2_k_done

    # C[i][k] = C_row_base + k*8
    movq    %rdx, %rax
    salq    $3, %rax
    addq    %r14, %rax
    movsd   (%rax), %xmm1

    # D[k][j] = D + k*(nl*8) + j*8
    movq    %rdx, %rax
    imulq   %r8, %rax           # k * (nl*8)
    addq    %r9, %rax           # D + k*(nl*8)
    movq    %rsi, %r11
    salq    $3, %r11            # j*8
    addq    %r11, %rax          # D + k*(nl*8) + j*8
    mulsd   (%rax), %xmm1

    addsd   %xmm1, %xmm0

    addl    $1, %edx
    jmp     .Lp2_k

.Lp2_k_done:
    # Store F[i][j] = r15 + j*8
    movq    %rsi, %rax
    salq    $3, %rax
    addq    %r15, %rax
    movsd   %xmm0, (%rax)

    addl    $1, %esi
    jmp     .Lp2_j

.Lp2_next_i:
    addl    $1, %rcx
    jmp     .Lp2_i

.Lp2_done_i:
    # Phase 3: G = E * F
    # G is ni x nl, E is ni x nj, F is nj x nl
    movq    0(%rsp), %rbx       # ni (rows of G, rows of E)
    movq    8(%rsp), %r10       # nj (cols of E, rows of F)
    movq    40(%rsp), %r11      # E
    movq    64(%rsp), %r9       # F
    movq    88(%rsp), %r12      # G
    movq    24(%rsp), %r13      # nl (cols of G, cols of F)

    xorl    %ecx, %ecx          # i = 0 (over ni)
.Lp3_i:
    cmpq    %rbx, %rcx
    jge     .Lp3_done_i

    # E_row_base = E + i * nj * 8
    movq    %rcx, %rax
    imulq   %r10, %rax
    salq    $3, %rax
    addq    %r11, %rax
    movq    %rax, %r14          # E_row_base

    # G_row_base = G + i * nl * 8
    movq    %rcx, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r12, %rax
    movq    %rax, %r15          # G_row_base

    xorl    %esi, %esi          # j = 0 (over nl)
.Lp3_j:
    cmpq    %r13, %rsi
    jge     .Lp3_next_i

    # F_col_base = F + j * 8
    # stride for F is nl * 8
    movq    %r13, %r8
    salq    $3, %r8             # r8 = nl*8

    xorl    %edx, %edx          # k = 0 (over nj)
    xorps   %xmm0, %xmm0        # sum = 0.0

.Lp3_k:
    cmpq    %r10, %rdx
    jge     .Lp3_k_done

    # E[i][k] = E_row_base + k*8
    movq    %rdx, %rax
    salq    $3, %rax
    addq    %r14, %rax
    movsd   (%rax), %xmm1

    # F[k][j] = F + k*(nl*8) + j*8
    movq    %rdx, %rax
    imulq   %r8, %rax           # k * (nl*8)
    addq    %r9, %rax           # F + k*(nl*8)
    movq    %rsi, %r11
    salq    $3, %r11            # j*8
    addq    %r11, %rax          # F + k*(nl*8) + j*8
    mulsd   (%rax), %xmm1

    addsd   %xmm1, %xmm0

    addl    $1, %edx
    jmp     .Lp3_k

.Lp3_k_done:
    # Store G[i][j] = r15 + j*8
    movq    %rsi, %rax
    salq    $3, %rax
    addq    %r15, %rax
    movsd   %xmm0, (%rax)

    addl    $1, %esi
    jmp     .Lp3_j

.Lp3_next_i:
    addl    $1, %rcx
    jmp     .Lp3_i

.Lp3_done_i:
    # Epilogue
    addq    $48, %rsp
    popq    %r9
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

	.size mm3, .-mm3
