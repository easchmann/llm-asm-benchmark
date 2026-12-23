    .text
    .globl mm2
    .type mm2, @function
    .align 16

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbx
    pushq   %rax
    subq    $16, %rsp              # Align stack to 16 bytes

    # System V AMD64 calling convention:
    # ni    = rdi
    # nj    = rsi
    # nk    = rdx
    # nl    = rcx
    # alpha = xmm0
    # beta  = xmm1
    # tmp   = r8
    # A     = r9
    # B     = [rbp+16]  (after pushing rbp and our regs, need to check)
    # C     = [rbp+24]
    # D     = [rbp+32]

    # Let me recompute the stack offsets.
    # Original rsp on entry: rsp0
    # pushq %rbp        -> rsp0-8, rbp saved
    # movq %rsp, %rbp   -> rbp = rsp0-8
    # pushq %r15        -> rsp0-16
    # pushq %r14        -> rsp0-24
    # pushq %r13        -> rsp0-32
    # pushq %r12        -> rsp0-40
    # pushq %r11        -> rsp0-48
    # pushq %r10        -> rsp0-56
    # pushq %rbx        -> rsp0-64
    # pushq %rax        -> rsp0-72
    # subq $16, %rsp    -> rsp0-88
    # 
    # rbp = rsp0-8
    # B is at stack offset 40 from rsp0 (7th argument, 0-indexed: args 0-5 in regs, 6 in r8, 7 in r9, 8,9,10 on stack)
    # Wait: arguments are:
    # 0: rdi (ni)
    # 1: rsi (nj)
    # 2: rdx (nk)
    # 3: rcx (nl)
    # 4: xmm0 (alpha)
    # 5: xmm1 (beta)
    # 6: r8 (tmp)
    # 7: r9 (A)
    # 8: stack (B) at [rsp0+8] before any pushes? No.
    # In System V, integer args: rdi, rsi, rdx, rcx, r8, r9, then stack.
    # So arg 8 (B) is at [rsp0 + 8] (since stack is 16-byte aligned at entry, first stack arg is at rsp+8)
    # Actually, let's be more careful. The caller pushes args onto stack starting at rsp+0? 
    # In System V AMD64, the first stack argument is at [rsp] after the call instruction has pushed the return address.
    # So when we enter mm2, [rsp] = return address, [rsp+8] = first stack arg (B), [rsp+16] = C, [rsp+24] = D.
    # 
    # rbp = rsp0 - 8 (after pushq %rbp)
    # So B = [rbp+16], C = [rbp+24], D = [rbp+32]
    
    # Save sizes and pointers
    movq    %rdi, %r15             # r15 = ni
    movq    %rsi, %rbx             # rbx = nj
    movq    %rdx, %r12             # r12 = nk
    movq    %rcx, %r13             # r13 = nl
    movq    %r8,  %r14             # r14 = tmp
    movq    %r9,  %r11             # r11 = A
    movq    16(%rbp), %r10         # r10 = B
    movq    24(%rbp), %rcx         # rcx = C
    movq    32(%rbp), %rdx         # rdx = D

    # Save alpha and beta to xmm3 and xmm4 to preserve them
    movapd  %xmm0, %xmm3           # xmm3 = alpha
    movapd  %xmm1, %xmm4           # xmm4 = beta

    # ============================================================
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # A is ni x nk, B is nk x nj, tmp is ni x nj
    # ============================================================
    movq    $0, %r8                # i = 0
.L_p1_i_check:
    cmpq    %r15, %r8
    jge     .L_p1_done

    # A_row_start = A + i*nk
    movq    %r8, %rax
    imulq   %r12, %rax             # rax = i * nk
    leaq    (%r11,%rax,8), %rsi    # rsi = &A[i*nk]

    movq    $0, %r9                # j = 0
.L_p1_j_check:
    cmpq    %rbx, %r9
    jge     .L_p1_i_next

    # For fixed i, j: compute sum_k A[i][k]*B[k][j]
    # B[k][j] = B[k*nj + j], step k by 1, address changes by nj*8
    leaq    (%r10,%r9,8), %rdi     # rdi = &B[0*nj + j] = &B[j]

    xorpd   %xmm2, %xmm2           # sum = 0
    movq    $0, %rax               # k = 0
.L_p1_k_body:
    cmpq    %r12, %rax
    jge     .L_p1_k_done

    # A[i][k] = *(rsi + k*8)
    movsd   (%rsi,%rax,8), %xmm5

    # B[k][j] = *(rdi + k*nj*8)
    movq    %rax, %r11
    imulq   %rbx, %r11             # r11 = k * nj
    leaq    (%rdi,%r11,8), %r11    # r11 = &B[k][j]
    movsd   (%r11), %xmm6

    mulsd   %xmm6, %xmm5           # xmm5 = A[i][k] * B[k][j]
    addsd   %xmm5, %xmm2           # sum +=

    incq    %rax
    jmp     .L_p1_k_body
.L_p1_k_done:

    # tmp[i*nj + j] = alpha * sum
    movq    %r8, %rax
    imulq   %rbx, %rax             # rax = i * nj
    addq    %r9, %rax              # rax = i*nj + j
    leaq    (%r14,%rax,8), %rax    # rax = &tmp[i*nj+j]

    # Compute alpha * sum using xmm3 (alpha) and xmm2 (sum)
    movapd  %xmm2, %xmm5           # xmm5 = sum
    mulsd   %xmm3, %xmm5           # xmm5 = alpha * sum
    movsd   %xmm5, (%rax)          # tmp[i*nj+j] = alpha * sum

    incq    %r9
    jmp     .L_p1_j_check
.L_p1_i_next:
    incq    %r8
    jmp     .L_p1_i_check
.L_p1_done:

    # ============================================================
    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # tmp is ni x nj, C is nj x nl, D is ni x nl
    # ============================================================
    movq    $0, %r8                # i = 0
.L_p2_i_check:
    cmpq    %r15, %r8
    jge     .L_p2_done

    # tmp_row_start = tmp + i*nj
    movq    %r8, %rax
    imulq   %rbx, %rax             # rax = i * nj
    leaq    (%r14,%rax,8), %rsi    # rsi = &tmp[i*nj]

    movq    $0, %r9                # j = 0
.L_p2_j_check:
    cmpq    %r13, %r9
    jge     .L_p2_i_next

    # For fixed i, j: sum_k tmp[i][k]*C[k][j] for k in [0, nj)
    # C[k][j] = C[k*nl + j]
    leaq    (%rcx,%r9,8), %rdi     # rdi = &C[0*nl + j] = &C[j]

    xorpd   %xmm2, %xmm2           # sum = 0
    movq    $0, %rax               # k = 0
.L_p2_k_body:
    cmpq    %rbx, %rax
    jge     .L_p2_k_done

    # tmp[i][k] = *(rsi + k*8)
    movsd   (%rsi,%rax,8), %xmm5

    # C[k][j] = C[k*nl + j] = rdi + k*nl*8
    movq    %rax, %r11
    imulq   %r13, %r11             # r11 = k * nl
    leaq    (%rdi,%r11,8), %r11    # r11 = &C[k][j]
    movsd   (%r11), %xmm6

    mulsd   %xmm6, %xmm5           # tmp[i][k] * C[k][j]
    addsd   %xmm5, %xmm2           # sum +=

    incq    %rax
    jmp     .L_p2_k_body
.L_p2_k_done:

    # D[i][j] = beta * D[i][j] + sum
    # D is ni x nl, so D[i*nl + j]
    movq    %r8, %rax
    imulq   %r13, %rax             # rax = i * nl
    addq    %r9, %rax              # rax = i*nl + j
    leaq    (%rdx,%rax,8), %rax    # rax = &D[i*nl+j]

    movsd   (%rax), %xmm5          # xmm5 = D[i][j]
    mulsd   %xmm4, %xmm5           # xmm5 = beta * D[i][j] (beta in xmm4)
    addsd   %xmm2, %xmm5           # xmm5 = beta * D[i][j] + sum
    movsd   %xmm5, (%rax)          # D[i][j] = xmm5

    incq    %r9
    jmp     .L_p2_j_check
.L_p2_i_next:
    incq    %r8
    jmp     .L_p2_i_check
.L_p2_done:

    addq    $16, %rsp
    popq    %rax
    popq    %rbx
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size mm2, .-mm2
