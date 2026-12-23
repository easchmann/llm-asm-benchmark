    .globl mm2
    .type mm2, @function
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes: D = alpha * (A * B) * C + beta * D
# All matrices are row-major.
# A: ni x nk, B: nk x nj, C: nj x nl, D/tmp: ni x nl / ni x nj

# System V ABI argument mapping:
#   %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl
#   %xmm0=alpha, %xmm1=beta
#   %r8=tmp, %r9=A, %r10=B, %r11=C
#   D = 7th integer/pointer arg, on stack at entry_rsp+8

mm2:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $40, %rsp              # 6*8+40=88 bytes below entry rsp (16-byte aligned)

    # D is at entry_rsp+8 = current_rsp + 88 + 8 = current_rsp + 96
    movsd  %xmm0,  0(%rsp)     # save alpha
    movsd  %xmm1,  8(%rsp)     # save beta
    movq   96(%rsp), 16(%rsp)  # save D pointer
    mov    %rcx,    24(%rsp)   # save nl

    # Assign to callee-saved / stable registers
    mov    %r9,  %r12          # r12 = A
    mov    %r10, %r13          # r13 = B
    mov    %r11, %r14          # r14 = C
    mov    %r8,  %rbx          # rbx = tmp
    mov    %rdi, %r9           # r9  = ni
    mov    %rsi, %r10          # r10 = nj
    mov    %rdx, %r11          # r11 = nk
    # rcx = nl (also at 24(%rsp))

    ##########################################################
    # Phase 1: tmp = A * B
    # tmp[i][j] = sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    ##########################################################
    xor    %rax, %rax               # i = 0
.Lp1_i:
    cmp    %r9, %rax                # i < ni?
    jae    .Lp1_done

    # Precompute i*nk for A row indexing
    mov    %rax, %rdx
    imul   %r11, %rdx               # rdx = i * nk

    xor    %rdi, %rdi               # j = 0
.Lp1_j:
    cmp    %r10, %rdi               # j < nj?
    jae    .Lp1_next_i

    # Inner dot product over k
    xorpd  %xmm0, %xmm0             # sum = 0.0
    xor    %rcx, %rcx               # k = 0
.Lp1_k:
    # Load A[i*nk + k]
    mov    %rdx, %rsi
    add    %rcx, %rsi               # rsi = i*nk + k
    movsd  (%r12, %rsi, 8), %xmm1

    # Load B[k*nj + j]
    mov    %rcx, %rsi
    imul   %r10, %rsi               # rsi = k*nj
    add    %rdi, %rsi               # rsi = k*nj + j
    movsd  (%r13, %rsi, 8), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %rcx
    cmp    %r11, %rcx
    jne    .Lp1_k

    # Store tmp[i*nj + j] = sum
    mov    %rax, %rsi
    imul   %r10, %rsi               # rsi = i*nj
    add    %rdi, %rsi               # rsi = i*nj + j
    movsd  %xmm0, (%rbx, %rsi, 8)

    inc    %rdi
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
    cmp    %r9, %rax
    jae    .Lp2_done

    # Pointer to start of row i in tmp
    mov    %rax, %rdx
    imul   %r10, %rdx               # rdx = i * nj
    lea    (%rbx, %rdx, 8), %rdx    # rdx = &tmp[i][0]

    xor    %rcx, %rcx               # j = 0
.Lp2_j:
    movsd  (%rdx), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, (%rdx)
    addq   $8, %rdx
    inc    %rcx
    cmp    %r10, %rcx
    jne    .Lp2_j

    inc    %rax
    jmp    .Lp2_i
.Lp2_done:

    ##########################################################
    # Phase 3: D = (tmp * C) + beta * D
    # D[i][k] = sum_{j=0}^{nj-1} tmp[i*nj+j]*C[j*nl+k] + beta*D[i*nl+k]
    ##########################################################
    mov    24(%rsp), %r12           # r12 = nl
    movsd  8(%rsp), %xmm0           # beta
    movq   16(%rsp), %r15           # r15 = D

    xor    %rax, %rax               # i = 0
.Lp3_i:
    cmp    %r9, %rax
    jae    .Lp3_done

    # Precompute i*nj (row base in tmp)
    mov    %rax, %rdx
    imul   %r10, %rdx               # rdx = i * nj

    xor    %rdi, %rdi               # k = 0
.Lp3_k:
    cmp    %r12, %rdi               # k < nl?
    jae    .Lp3_next_i

    # Dot product over j: sum_j tmp[i*nj+j] * C[j*nl+k]
    xorpd  %xmm1, %xmm1             # sum = 0.0
    xor    %rcx, %rcx               # j = 0
.Lp3_j:
    # tmp[i*nj + j]
    mov    %rdx, %rsi
    add    %rcx, %rsi               # rsi = i*nj + j
    movsd  (%rbx, %rsi, 8), %xmm2

    # C[j*nl + k]
    mov    %rcx, %rsi
    imul   %r12, %rsi               # rsi = j*nl
    add    %rdi, %rsi               # rsi = j*nl + k
    movsd  (%r14, %rsi, 8), %xmm3

    mulsd  %xmm3, %xmm2
    addsd  %xmm2, %xmm1

    inc    %rcx
    cmp    %r10, %rcx
    jne    .Lp3_j

    # D[i*nl + k] = sum + beta * D[i*nl + k]
    mov    %rax, %rsi
    imul   %r12, %rsi               # rsi = i*nl
    add    %rdi, %rsi               # rsi = i*nl + k
    movsd  (%r15, %rsi, 8), %xmm2
    mulsd  %xmm0, %xmm2             # beta * D[i][k]
    addsd  %xmm1, %xmm2             # sum + beta*D[i][k]
    movsd  %xmm2, (%r15, %rsi, 8)

    inc    %rdi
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
