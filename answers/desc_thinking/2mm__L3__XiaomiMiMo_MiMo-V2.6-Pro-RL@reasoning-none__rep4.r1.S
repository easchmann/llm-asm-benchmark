    .text
    .globl mm2
mm2:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $56, %rsp           # keep 16-byte alignment (7 pushes -> use 8*7=56)

    # locals:
    # -8(%rbp)  ni
    # -16(%rbp) nj
    # -24(%rbp) nk
    # -32(%rbp) nl
    # -40(%rbp) alpha
    # -48(%rbp) beta

    mov    %rdi, -8(%rbp)       # ni
    mov    %rsi, -16(%rbp)      # nj
    mov    %rdx, -24(%rbp)      # nk
    mov    %rcx, -32(%rbp)      # nl
    movsd  %xmm0, -40(%rbp)     # alpha
    movsd  %xmm1, -48(%rbp)     # beta

    # heap arguments at 16(%rbp),24,32,40,48
    mov    16(%rbp), %r8        # tmp
    mov    24(%rbp), %r9        # A
    mov    32(%rbp), %r10       # B
    mov    40(%rbp), %r11       # C
    mov    48(%rbp), %r12       # D

    # save alpha -> xmm15, beta -> xmm14
    movsd  -40(%rbp), %xmm15
    movsd  -48(%rbp), %xmm14

    # =====================================================================
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
    # =====================================================================
    xor    %rsi, %rsi
.Lp1_i:
    cmp    -8(%rbp), %rsi
    jge    .Lp1_done

    # r13 = &A[i][0] ; r14 = &tmp[i][0]
    mov    %rsi, %rax
    imul   -24(%rbp), %rax
    lea    (%r9, %rax, 8), %r13

    mov    %rsi, %rax
    imul   -16(%rbp), %rax
    lea    (%r8, %rax, 8), %r14

    # zero tmp row
    xor    %rcx, %rcx
.Lp1_zero:
    cmp    -16(%rbp), %rcx
    jge    .Lp1_zero_done
    movq   $0, (%r14, %rcx, 8)
    inc    %rcx
    jmp    .Lp1_zero
.Lp1_zero_done:

    xor    %rdx, %rdx
.Lp1_k:
    cmp    -24(%rbp), %rdx
    jge    .Lp1_next_i

    # xmm2 = alpha * A[i][k]
    movsd  (%r13, %rdx, 8), %xmm2
    mulsd  %xmm15, %xmm2

    # r15 = &B[k][0]
    mov    %rdx, %rax
    imul   -16(%rbp), %rax
    lea    (%r10, %rax, 8), %r15

    xor    %rdi, %rdi
.Lp1_j_vec:
    mov    -16(%rbp), %rax
    sub    %rdi, %rax
    cmp    $2, %rax
    jl     .Lp1_j_scal

    movupd (%r15, %rdi, 8), %xmm3
    movupd (%r14, %rdi, 8), %xmm4
    movddup %xmm2, %xmm5
    mulpd  %xmm5, %xmm3
    addpd  %xmm3, %xmm4
    movupd %xmm4, (%r14, %rdi, 8)

    add    $2, %rdi
    jmp    .Lp1_j_vec

.Lp1_j_scal:
    cmp    -16(%rbp), %rdi
    jge    .Lp1_next_k

    movsd  (%r15, %rdi, 8), %xmm3
    mulsd  %xmm2, %xmm3
    movsd  (%r14, %rdi, 8), %xmm4
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%r14, %rdi, 8)

    inc    %rdi
    jmp    .Lp1_j_scal

.Lp1_next_k:
    inc    %rdx
    jmp    .Lp1_k

.Lp1_next_i:
    inc    %rsi
    jmp    .Lp1_i

.Lp1_done:

    # =====================================================================
    # Phase 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]
    # =====================================================================
    xor    %rsi, %rsi
.Lp2_i:
    cmp    -8(%rbp), %rsi
    jge    .Lp2_done

    # r13 = &D[i][0]
    mov    %rsi, %rax
    imul   -32(%rbp), %rax
    lea    (%r12, %rax, 8), %r13

    # r14 = &tmp[i][0]
    mov    %rsi, %rax
    imul   -16(%rbp), %rax
    lea    (%r8, %rax, 8), %r14

    # scale D row by beta
    xor    %rdi, %rdi
.Lp2_scale_vec:
    mov    -32(%rbp), %rax
    sub    %rdi, %rax
    cmp    $2, %rax
    jl     .Lp2_scale_scal

    movupd (%r13, %rdi, 8), %xmm3
    movddup %xmm14, %xmm4
    mulpd  %xmm4, %xmm3
    movupd %xmm3, (%r13, %rdi, 8)

    add    $2, %rdi
    jmp    .Lp2_scale_vec

.Lp2_scale_scal:
    cmp    -32(%rbp), %rdi
    jge    .Lp2_scale_done

    movsd  (%r13, %rdi, 8), %xmm3
    mulsd  %xmm14, %xmm3
    movsd  %xmm3, (%r13, %rdi, 8)
    inc    %rdi
    jmp    .Lp2_scale_scal
.Lp2_scale_done:

    xor    %rdx, %rdx
.Lp2_j:
    cmp    -16(%rbp), %rdx
    jge    .Lp2_next_i

    movsd  (%r14, %rdx, 8), %xmm2

    # r15 = &C[j][0]
    mov    %rdx, %rax
    imul   -32(%rbp), %rax
    lea    (%r11, %rax, 8), %r15

    xor    %rdi, %rdi
.Lp2_l_vec:
    mov    -32(%rbp), %rax
    sub    %rdi, %rax
    cmp    $2, %rax
    jl     .Lp2_l_scal

    movupd (%r15, %rdi, 8), %xmm3
    movupd (%r13, %rdi, 8), %xmm4
    movddup %xmm2, %xmm5
    mulpd  %xmm5, %xmm3
    addpd  %xmm3, %xmm4
    movupd %xmm4, (%r13, %rdi, 8)

    add    $2, %rdi
    jmp    .Lp2_l_vec

.Lp2_l_scal:
    cmp    -32(%rbp), %rdi
    jge    .Lp2_next_j

    movsd  (%r15, %rdi, 8), %xmm3
    mulsd  %xmm2, %xmm3
    movsd  (%r13, %rdi, 8), %xmm4
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%r13, %rdi, 8)

    inc    %rdi
    jmp    .Lp2_l_scal

.Lp2_next_j:
    inc    %rdx
    jmp    .Lp2_j

.Lp2_next_i:
    inc    %rsi
    jmp    .Lp2_i

.Lp2_done:

    add    $56, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
