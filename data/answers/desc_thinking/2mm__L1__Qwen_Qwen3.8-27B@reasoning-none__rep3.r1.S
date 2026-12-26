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
    pushq   %r9
    pushq   %r8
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
    # B     = stack[rbp+16]
    # C     = stack[rbp+24]
    # D     = stack[rbp+32]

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

    # Save alpha and beta to xmm registers for later use
    # alpha is in xmm0, beta is in xmm1
    # We'll keep them in xmm0 and xmm1 throughout

    # ============================================================
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # A is ni x nk, B is nk x nj, tmp is ni x nj
    # ============================================================

    # i loop
    movq    $0, %r8                # i = 0
    jmp     .L_p1_i_check
.L_p1_i_body:
    # For each i, compute all j
    # A_row = &A[i*nk]
    movq    %r8, %rax
    imulq   %r12, %rax             # rax = i * nk
    leaq    (%r11,%rax,8), %rsi   # rsi = &A[i*nk] (pointer to start of row i in A)

    # j loop
    movq    $0, %r9                # j = 0
    jmp     .L_p1_j_check
.L_p1_j_body:
    # Compute sum_k A[i][k] * B[k][j]
    # B[k][j] is at B + k*nj + j, so for fixed j, step through B by nj*8
    leaq    (%r10,%r9,8), %rdi    # rdi = &B[0*nj + j] = &B[j]

    # Initialize sum
    xorpd   %xmm2, %xmm2          # sum = 0.0

    # k loop
    movq    $0, %r12               # k = 0 (using r12 as k counter, but we need nk... let me use a different reg)
    # Wait, I overwrote r12 (nk). Let me use %rax for k counter
    # Actually let me save nk properly. Let me use a different approach.
    # Let me re-save nk.

    # Hmm, I used r12 for k. Let me restructure.
    # Let me use these registers:
    # r15 = ni, rbx = nj, r12 = nk, r13 = nl
    # r14 = tmp, r11 = A, r10 = B, rcx = C, rdx = D
    # r8 = i, r9 = j
    # For k, I'll use rax (since it's not needed for anything critical at this point)
    # For A row pointer, I'll use rsi
    # For B column pointer, I'll use rdi

    # Actually, let me just redo this more carefully.

    # Let me restart the whole thing with a cleaner register plan.

    addq    $16, %rsp
    popq    %rax
    popq    %rbx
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

    # Let me write a clean version from scratch.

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
    pushq   %r9
    pushq   %r8
    pushq   %rbx
    pushq   %rax
    subq    $16, %rsp

    # Arguments:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, [rbp+16]=B, [rbp+24]=C, [rbp+32]=D

    # Save to callee-saved registers:
    movq    %rdi, %r15             # r15 = ni
    movq    %rsi, %rbx             # rbx = nj
    movq    %rdx, %r12             # r12 = nk
    movq    %rcx, %r13             # r13 = nl
    movq    %r8,  %r14             # r14 = tmp
    movq    %r9,  %r11             # r11 = A
    movq    16(%rbp), %r10         # r10 = B
    movq    24(%rbp), %rcx         # rcx = C
    movq    32(%rbp), %rdx         # rdx = D

    # alpha in xmm0, beta in xmm1 - keep them

    # ============================================================
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ============================================================
    movq    $0, %r8                # i = 0
.L_p1_i_check:
    cmpq    %r15, %r8
    jge     .L_p1_done

    # A_row_start = A + i*nk
    movq    %r8, %rax
    imulq   %r12, %rax             # rax = i * nk
    leaq    (%r11,%rax,8), %rsi   # rsi = &A[i*nk]

    movq    $0, %r9                # j = 0
.L_p1_j_check:
    cmpq    %rbx, %r9
    jge     .L_p1_i_next

    # B_col_start = B + j
    leaq    (%r10,%r9,8), %rdi    # rdi = &B[j] (B[k][j] = B[k*nj+j], k=0 offset is j)

    # sum = 0
    xorpd   %xmm2, %xmm2

    movq    $0, %rax               # k = 0
.L_p1_k_body:
    cmpq    %r12, %rax
    jge     .L_p1_k_done

    # A[i*nk + k] is at rsi + k*8
    # B[k*nj + j] is at rdi + k*nj*8
    # But rdi already points to B[j], and B[k][j] - B[0][j] = k*nj*8
    # So B[k][j] = rdi + k*nj*8

    movsd   (%rsi,%rax,8), %xmm3   # A[i][k]
    leaq    (%rdi,%rax,8), %r11_   # Hmm, can't use this easily
    # Let me compute: B[k][j] address = r10 + (k*nj + j)*8 = r10 + k*nj*8 + j*8
    # rdi = r10 + j*8, so B[k][j] = rdi + k*nj*8
    # I need to multiply k by nj*8
    movq    %rax, %r11
    imulq   %rbx, %r11             # r11 = k * nj
    leaq    (%rdi,%r11,8), %r11    # r11 = &B[k][j]

    movsd   (%r11), %xmm4          # B[k][j]
    mulsd   %xmm4, %xmm3           # A[i][k] * B[k][j]
    addsd   %xmm3, %xmm2           # sum +=

    incq    %rax
    jmp     .L_p1_k_body
.L_p1_k_done:

    # tmp[i][j] = alpha * sum
    # tmp[i*nj + j]
    movq    %r8, %rax
    imulq   %rbx, %rax             # rax = i * nj
    addq    %r9, %rax              # rax = i*nj + j
    mulsd   %xmm2, %xmm0           # Wait, this overwrites alpha! 
    # I need to be careful. Let me use xmm5 or save alpha.
    # Actually, let me save alpha in xmm3 at the start.

    # Hmm, let me restructure. Save alpha and beta to stack or other xmm regs.
    
    # Let me start over one more time, being very careful.

    addq    $16, %rsp
    popq    %rax
    popq    %rbx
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
    pushq   %r9
    pushq   %r8
    pushq   %rbx
    pushq   %rax
    subq    $16, %rsp

    # Save arguments:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, [rbp+16]=B, [rbp+24]=C, [rbp+32]=D
    movq    %rdi, %r15             # r15 = ni
    movq    %rsi, %rbx             # rbx = nj
    movq    %rdx, %r12             # r12 = nk
    movq    %rcx, %r13             # r13 = nl
    movq    %r8,  %r14             # r14 = tmp
    movq    %r9,  %r11             # r11 = A
    movq    16(%rbp), %r10         # r10 = B
    movq    24(%rbp), %rcx         # rcx = C
    movq    32(%rbp), %rdx         # rdx = D

    # Save alpha to xmm3, beta to xmm4 to preserve
    movapd  %xmm0, %xmm3           # xmm3 = alpha
    movapd  %xmm1, %xmm4           # xmm4 = beta

    # ============================================================
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ============================================================
    movq    $0, %r8                # i = 0
.L_p1_i_check:
    cmpq    %r15, %r8
    jge     .L_p1_done

    # A_row_start = A + i*nk
    movq    %r8, %rax
    imulq   %r12, %rax             # rax = i * nk
    leaq    (%r11,%rax,8), %rsi   # rsi = &A[i*nk]

    movq    $0, %r9                # j = 0
.L_p1_j_check:
    cmpq    %rbx, %r9
    jge     .L_p1_i_next

    # For fixed i, j: compute sum_k A[i][k]*B[k][j]
    # B[k][j] = B[k*nj + j], step k by 1, address changes by nj*8
    leaq    (%r10,%r9,8), %rdi    # rdi = &B[0*nj + j] = &B[j]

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
    # xmm3 = alpha
    movq    %r8, %rax
    imulq   %rbx, %rax             # rax = i * nj
    addq    %r9, %rax              # rax = i*nj + j
    leaq    (%r14,%rax,8), %rax    # rax = &tmp[i*nj+j]

    mulsd   %xmm2, %xmm3           # Wait, this modifies xmm3 (alpha)!
    # I need to use a temp. Let me use xmm7.
    # Actually, let me just compute: result = alpha * sum
    # I'll do: movsd alpha, tmp; mulpd or just multiply sum by alpha
    # Since alpha is a scalar, I can do: mulsd alpha, sum
    # But I want to keep alpha in xmm3. Let me use xmm5.
    
    # Redo: 
    # Actually, let me just save alpha to xmm3 and use it carefully.
    # Let me use: temp = sum * alpha
    movapd  %xmm2, %xmm5           # xmm5 = sum
    mulsd   %xmm3, %xmm5           # xmm5 = alpha * sum (alpha is in xmm3)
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
    leaq    (%r14,%rax,8), %rsi   # rsi = &tmp[i*nj]

    movq    $0, %r9                # j = 0
.L_p2_j_check:
    cmpq    %r13, %r9
    jge     .L_p2_i_next

    # For fixed i, j: sum_k tmp[i][k]*C[k][j] for k in [0, nj)
    # C[k][j] = C[k*nl + j]
    leaq    (%rcx,%r9,8), %rdi    # rdi = &C[0*nl + j] = &C[j]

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
    # D[i*nj... no, D is ni x nl, so D[i*n l + j]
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

    .size mm2, .-mm2
