    .text
    .globl mm2
    .type mm2, @function
    .section .note.GNU-stack,"",@progbits

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes: D = alpha * (A * B) * C + beta * D
#
# System V ABI:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl
#   xmm0=alpha, xmm1=beta
#   r8=tmp, r9=A
#   B at 16(%rsp) on entry, C at 24(%rsp), D at 32(%rsp)

mm2:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $40, %rsp

    # Stack layout from rsp:
    # [rsp+0]  = alpha (local)
    # [rsp+8]  = beta (local)
    # [rsp+16] = D (local)
    # [rsp+40] = r15
    # [rsp+48] = r14
    # [rsp+56] = r13
    # [rsp+64] = r12
    # [rsp+72] = rbx
    # [rsp+80] = rbp
    # [rsp+88] = return address
    # [rsp+96] = B
    # [rsp+104]= C
    # [rsp+112]= D

    # Load B, C, D from stack into registers
    mov    96(%rsp),  %r10         # r10 = B
    mov    104(%rsp), %r11         # r11 = C
    mov    112(%rsp), %rax
    mov    %rax, 16(%rsp)         # store D locally

    # Store alpha, beta
    movsd  %xmm0, 0(%rsp)         # alpha
    movsd  %xmm1, 8(%rsp)         # beta

    # Assign dimensions to callee-saved registers
    mov    %rdi, %r12             # r12 = ni
    mov    %rsi, %r13             # r13 = nj
    mov    %rdx, %r14             # r14 = nk
    mov    %rcx, %r15             # r15 = nl
    mov    %r8,  %rbx             # rbx = tmp
    # r9 = A (caller-saved, use directly)
    # r10 = B, r11 = C (loaded above)

    ##########################################################
    # Phase 1: tmp = A * B
    # tmp[i][j] = sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    ##########################################################
    xor    %rax, %rax                # i = 0
.Lp1_i:
    cmp    %r12, %rax
    jae    .Lp1_done

    # A row base: &A[i][0]
    mov    %rax, %rdx
    imul   %r14, %rdx               # rdx = i * nk
    lea    (%r9, %rdx, 8), %rdi    # rdi = &A[i][0]

    xor    %rcx, %rcx               # j = 0
.Lp1_j:
    cmp    %r13, %rcx
    jae    .Lp1_next_i

    xorpd  %xmm0, %xmm0             # sum = 0.0
    xor    %rsi, %rsi               # k = 0
.Lp1_k:
    # A[i][k]
    movsd  (%rdi, %rsi, 8), %xmm1
    # B[k][j]
    mov    %rsi, %rdx
    imul   %r13, %rdx               # rdx = k * nj
    add    %rcx, %rdx               # rdx = k * nj + j
    movsd  (%r10, %rdx, 8), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %rsi
    cmp    %r14, %rsi
    jne    .Lp1_k

    # Store tmp[i][j]
    mov    %rax, %rdx
    imul   %r13, %rdx               # rdx = i * nj
    add    %rcx, %rdx               # rdx = i * nj + j
    movsd  %xmm0, (%rbx, %rdx, 8)

    inc    %rcx
    jmp    .Lp1_j
.Lp1_next_i:
    inc    %rax
    jmp    .Lp1_i
.Lp1_done:

    ##########################################################
    # Phase 2: tmp *= alpha
    ##########################################################
    movsd  0(%rsp), %xmm0           # alpha

    xor    %rax, %rax               # i = 0
.Lp2_i:
    cmp    %r12, %rax
    jae    .Lp2_done

    mov    %rax, %rdx
    imul   %r13, %rdx               # rdx = i * nj
    lea    (%rbx, %rdx, 8), %rsi   # rsi = &tmp[i][0]

    xor    %rcx, %rcx               # j = 0
.Lp2_j:
    movsd  (%rsi, %rcx, 8), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, (%rsi, %rcx, 8)
    inc    %rcx
    cmp    %r13, %rcx
    jne    .Lp2_j

    inc    %rax
    jmp    .Lp2_i
.Lp2_done:

    ##########################################################
    # Phase 3: D = (tmp * C) + beta * D
    # D[i][k] = sum_{j=0}^{nj-1} tmp[i*nj+j]*C[j*nl+k] + beta*D[i*nl+k]
    # r12=ni, r13=nj, r15=nl, rbx=tmp, r11=C
    ##########################################################
    mov    16(%rsp), %rdi           # rdi = D
    movsd  8(%rsp), %xmm0           # beta

    xor    %rax, %rax               # i = 0
.Lp3_i:
    cmp    %r12, %rax
    jae    .Lp3_done

    # tmp row base: &tmp[i][0]
    mov    %rax, %rdx
    imul   %r13, %rdx               # rdx = i * nj
    lea    (%rbx, %rdx, 8), %r9    # r9 = &tmp[i][0] (reuse r9, A no longer needed)

    # D row base: &D[i][0]
    mov    %rax, %rdx
    imul   %r15, %rdx               # rdx = i * nl
    lea    (%rdi, %rdx, 8), %r10   # r10 = &D[i][0] (reuse r10, B no longer needed)

    xor    %rcx, %rcx               # k = 0
.Lp3_k:
    cmp    %r15, %rcx
    jae    .Lp3_next_i

    # Dot product over j
    xorpd  %xmm1, %xmm1             # sum = 0.0
    xor    %rdx, %rdx               # j = 0
.Lp3_j:
    # tmp[i][j]
    movsd  (%r9, %rdx, 8), %xmm2
    # C[j][k] = C + j*nl + k
    mov    %rdx, %rsi
    imul   %r15, %rsi               # rsi = j * nl
    add    %rcx, %rsi               # rsi = j * nl + k
    movsd  (%r11, %rsi, 8), %xmm3

    mulsd  %xmm3, %xmm2
    addsd  %xmm2, %xmm1

    inc    %rdx
    cmp    %r13, %rdx
    jne    .Lp3_j

    # D[i][k] = sum + beta * D[i][k]
    movsd  (%r10, %rcx, 8), %xmm2
    mulsd  %xmm0, %xmm2
    addsd  %xmm1, %xmm2
    movsd  %xmm2, (%r10, %rcx, 8)

    inc    %rcx
    jmp    .Lp3_k
.Lp3_next_i:
    inc    %rax
    jmp    .Lp3_i
.Lp3_done:

    # Epilogue
    add    $40, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size mm2, . - mm2
