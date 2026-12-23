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
#   r8=tmp, r9=A, r10=B, r11=C
#   D = 7th arg on stack

mm2:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $40, %rsp

    # Save arguments to stable registers
    # D is at 88(%rsp) from current rsp (6 pushes*8 + 40 = 88)

    mov    %r11, 32(%rsp)       # temp: C to stack
    mov    %rdi, %r12          # r12 = ni
    mov    %rsi, %r13          # r13 = nj
    mov    %rdx, %r14          # r14 = nk
    mov    %rcx, %r15          # r15 = nl
    mov    %r8,  %rbx          # rbx = tmp
    mov    %r9,  %r11          # r11 = A
    mov    32(%rsp), %r9      # r9 = C
    mov    88(%rsp), %rdi     # temp: D
    mov    %rdi, 16(%rsp)     # save D pointer
    movsd  %xmm0, 0(%rsp)    # save alpha
    movsd  %xmm1, 8(%rsp)    # save beta
    # r10 = B (unchanged from entry)

    ##########################################################
    # Phase 1: tmp = A * B
    # tmp[i][j] = sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    # r12=ni, r13=nj, r14=nk, rbx=tmp, r11=A, r10=B
    ##########################################################
    xor    %rax, %rax               # i = 0
.Lp1_i:
    cmp    %r12, %rax               # i < ni?
    jae    .Lp1_done

    mov    %rax, %rdx
    imul   %r14, %rdx               # rdx = i * nk

    xor    %rcx, %rcx               # j = 0
.Lp1_j:
    cmp    %r13, %rcx               # j < nj?
    jae    .Lp1_next_i

    xorpd  %xmm0, %xmm0             # sum = 0.0
    xor    %rdi, %rdi               # k = 0
.Lp1_k:
    # A[i*nk + k]
    mov    %rdx, %rsi
    add    %rdi, %rsi               # rsi = i*nk + k
    movsd  (%r11, %rsi, 8), %xmm1

    # B[k*nj + j]
    mov    %rdi, %rsi
    imul   %r13, %rsi               # rsi = k*nj
    add    %rcx, %rsi               # rsi = k*nj + j
    movsd  (%r10, %rsi, 8), %xmm2

    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %rdi
    cmp    %r14, %rdi
    jne    .Lp1_k

    # Store tmp[i*nj + j]
    mov    %rax, %rsi
    imul   %r13, %rsi               # rsi = i*nj
    add    %rcx, %rsi               # rsi = i*nj + j
    movsd  %xmm0, (%rbx, %rsi, 8)

    inc    %rcx
    jmp    .Lp1_j
.Lp1_next_i:
    inc    %rax
    jmp    .Lp1_i
.Lp1_done:

    ##########################################################
    # Phase 2: tmp *= alpha
    # r12=ni, r13=nj, rbx=tmp
    ##########################################################
    movsd  0(%rsp), %xmm0           # alpha

    xor    %rax, %rax               # i = 0
.Lp2_i:
    cmp    %r12, %rax
    jae    .Lp2_done

    mov    %rax, %rdx
    imul   %r13, %rdx               # rdx = i * nj
    lea    (%rbx, %rdx, 8), %rsi    # rsi = &tmp[i][0]

    xor    %rcx, %rcx               # j = 0
.Lp2_j:
    movsd  (%rsi), %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, (%rsi)
    addq   $8, %rsi
    inc    %rcx
    cmp    %r13, %rcx
    jne    .Lp2_j

    inc    %rax
    jmp    .Lp2_i
.Lp2_done:

    ##########################################################
    # Phase 3: D = (tmp * C) + beta * D
    # D[i][k] = sum_{j=0}^{nj-1} tmp[i*nj+j]*C[j*nl+k] + beta*D[i*nl+k]
    # r12=ni, r13=nj, r15=nl, rbx=tmp, r9=C
    ##########################################################
    mov    16(%rsp), %rdi           # rdi = D
    movsd  8(%rsp), %xmm0           # beta

    xor    %rax, %rax               # i = 0
.Lp3_i:
    cmp    %r12, %rax               # i < ni?
    jae    .Lp3_done

    xor    %r8, %r8                 # k = 0
.Lp3_k:
    cmp    %r15, %r8                # k < nl?
    jae    .Lp3_next_i

    # Dot product over j
    xorpd  %xmm1, %xmm1             # sum = 0.0
    xor    %rcx, %rcx               # j = 0
.Lp3_j:
    # tmp[i*nj + j]
    mov    %rax, %rsi
    imul   %r13, %rsi               # rsi = i*nj
    add    %rcx, %rsi               # rsi = i*nj + j
    movsd  (%rbx, %rsi, 8), %xmm2

    # C[j*nl + k]
    mov    %rcx, %rsi
    imul   %r15, %rsi               # rsi = j*nl
    add    %r8, %rsi                # rsi = j*nl + k
    movsd  (%r9, %rsi, 8), %xmm3

    mulsd  %xmm3, %xmm2
    addsd  %xmm2, %xmm1

    inc    %rcx
    cmp    %r13, %rcx
    jne    .Lp3_j

    # D[i*nl + k] = sum + beta * D[i*nl + k]
    mov    %rax, %rsi
    imul   %r15, %rsi               # rsi = i*nl
    add    %r8, %rsi                # rsi = i*nl + k
    movsd  (%rdi, %rsi, 8), %xmm2
    mulsd  %xmm0, %xmm2
    addsd  %xmm1, %xmm2
    movsd  %xmm2, (%rdi, %rsi, 8)

    inc    %r8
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
.L_mm2_end:
    .size mm2, .L_mm2_end - mm2
