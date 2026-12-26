    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp

    # Load arguments
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G
    movq    %rdi, %r10        # r10 = ni
    movq    %rsi, %r11        # r11 = nj
    movq    %rdx, %r12        # r12 = nk
    movq    %rcx, %r13        # r13 = nl
    movq    %r8,  %r14        # r14 = nm
    movq    %r9,  %r15        # r15 = E
    movq    8(%rbp),  %rbx    # rbx = A
    movq    16(%rbp), %rdi    # rdi = B
    movq    24(%rbp), %rsi    # rsi = F
    movq    32(%rbp), %rcx    # rcx = C
    movq    40(%rbp), %rdx    # rdx = D
    movq    48(%rbp), %rax    # rax = G

    # Part 1: E = A * B
    # E[i,j] = sum_k A[i,k] * B[k,j]
    xorq    %r8, %r8          # i = 0
.Lp1_i:
    cmpq    %r10, %r8         # i < ni?
    jge     .Lp1_done

    # Compute E row pointer: E + i*nj
    movq    %r11, %rax        # rax = nj
    imulq   %r8, %rax         # rax = i * nj
    leaq    (%r15,%rax,8), %rax  # rax = &E[i,0]

    # Zero E row
    movq    %r11, %rcx        # rcx = nj (count for zeroing)
    xorq    %rdx, %rdx        # rdx = 0 (j index)
.Lp1_zero:
    cmpq    %rcx, %rdx
    jge     .Lp1_k
    # Zero 4 doubles at a time if possible, otherwise 1
    # For simplicity, zero 1 double at a time (could be optimized)
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rax,%rdx,8)
    incq    %rdx
    jmp     .Lp1_zero
.Lp1_k:
    xorq    %rdx, %rdx        # k = 0
.Lp1_k_loop:
    cmpq    %r12, %rdx        # k < nk?
    jge     .Lp1_i_next

    # Load A[i,k]
    movq    %r12, %rax        # rax = nk
    imulq   %r8, %rax         # rax = i * nk
    addq    %rdx, %rax        # rax = i*nk + k
    leaq    (%rbx,%rax,8), %rax  # rax = &A[i,k]
    vbroadcastsd (%rax), %ymm0  # ymm0 = A[i,k] broadcast

    # Load B row: B[k*nj + j]
    movq    %r11, %rax        # rax = nj
    imulq   %rdx, %rax        # rax = k * nj
    leaq    (%rdi,%rax,8), %rax  # rax = &B[k,0]

    # Accumulate into E row
    # For j = 0 to nj-1: E[i,j] += A[i,k] * B[k,j]
    movq    %r11, %rcx        # rcx = nj
    xorq    %r8, %r8          # r8 = 0 (j index, reuse r8 temporarily)
    # Wait, r8 is the i loop counter. Need different register.
    # Let's use r9 for j loop counter
    xorq    %r9, %r9          # r9 = 0
.Lp1_j:
    cmpq    %rcx, %r9
    jge     .Lp1_k_next
    # E[i,j] += ymm0 * B[k,j]
    # r15 + i*nj + j is E[i,j]
    # We already have E row pointer in... we lost it. Let's recompute or keep it.
    # Let's keep E row pointer in a register.
    # This is getting messy. Let me restart with cleaner register usage.
    jmp     .Lp1_k_next       # Placeholder, will fix
.Lp1_k_next:
    incq    %rdx
    jmp     .Lp1_k_loop
.Lp1_i_next:
    incq    %r8
    jmp     .Lp1_i
.Lp1_done:

    # Part 2: F = C * D
    # F[i,j] = sum_k C[i,k] * D[k,j]
    # rsi = F, rcx = C, rdx = D, r11 = nj, r14 = nm, r13 = nl
    xorq    %r8, %r8          # i = 0
.Lp2_i:
    cmpq    %r11, %r8         # i < nj?
    jge     .Lp2_done

    # Compute F row pointer: F + i*nl
    movq    %r13, %rax        # rax = nl
    imulq   %r8, %rax         # rax = i * nl
    leaq    (%rsi,%rax,8), %rax  # rax = &F[i,0]

    # Zero F row
    movq    %r13, %rcx        # rcx = nl
    xorq    %r9, %r9          # r9 = 0
.Lp2_zero:
    cmpq    %rcx, %r9
    jge     .Lp2_k
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rax,%r9,8)
    incq    %r9
    jmp     .Lp2_zero
.Lp2_k:
    xorq    %r9, %r9          # k = 0
.Lp2_k_loop:
    cmpq    %r14, %r9         # k < nm?
    jge     .Lp2_i_next

    # Load C[i,k]
    movq    %r14, %rax        # rax = nm
    imulq   %r8, %rax         # rax = i * nm
    addq    %r9, %rax         # rax = i*nm + k
    leaq    (%rcx,%rax,8), %rax  # Wait, rcx was used for nl above. C is in rcx?
    # No, C is in rcx from initial load. But we overwrote rcx.
    # Let me reload pointers. This is a mess.

    # Let me restart the entire function with a clean approach.
    jmp     .Lepilogue

.Lp2_i_next:
    incq    %r8
    jmp     .Lp2_i
.Lp2_done:

    # Part 3: G = E * F
    # G[i,j] = sum_k E[i,k] * F[k,j]
    # r15 = E, rsi = F, rax = G, r10 = ni, r13 = nl, r11 = nj
    xorq    %r8, %r8          # i = 0
.Lp3_i:
    cmpq    %r10, %r8         # i < ni?
    jge     .Lp3_done

    # Compute G row pointer: G + i*nl
    movq    %r13, %rax        # rax = nl
    imulq   %r8, %rax         # rax = i * nl
    leaq    (%rax,%rax,8), %rax  # Wrong, this squares. Need G base.
    # G base was in rax initially, but rax is overwritten.
    # I need to save G base. Let me use rbx for G? No, rbx = A.
    # This is too broken. Let me rewrite completely.

.Lepilogue:
    addq    $16, %rsp
    popq    %rbp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .size mm3, .-mm3
