.text
.globl mm3
.type mm3, @function
mm3:
    # Maintain 16-byte alignment: currently rsp+8 (after call). Push twice -> rsp+16.
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $128, %rsp           # scratch area for call-6 pointer arguments

    # Save incoming register arguments
    movq %rdi, %r12      # r12 = ni
    movq %rsi, %r13      # r13 = nj
    movq %rdx, %r14      # r14 = nk
    movq %rcx, %r15      # r15 = nl
    movq %r8,  %rbx      # rbx = nm
    movq %r9,  %rbp      # rbp = E

    # Incoming stack arguments (16-byte aligned):
    #   0(%rsp)  = A
    #   8(%rsp)  = B
    #   16(%rsp) = F
    #   24(%rsp) = C
    #   32(%rsp) = D
    #   40(%rsp) = G
    # Copy them to scratch so we have consistent, stable locations.
    movq 128+0(%rsp),  %rax
    movq %rax, 64(%rsp)          # 64(%rsp) = A
    movq 128+8(%rsp),  %rax
    movq %rax, 72(%rsp)          # 72(%rsp) = B
    movq 128+16(%rsp), %rax
    movq %rax, 80(%rsp)          # 80(%rsp) = F
    movq 128+24(%rsp), %rax
    movq %rax, 88(%rsp)          # 88(%rsp) = C
    movq 128+32(%rsp), %rax
    movq %rax, 96(%rsp)          # 96(%rsp) = D
    movq 128+40(%rsp), %rax
    movq %rax, 104(%rsp)         # 104(%rsp) = G

    # =========================================================
    # PHASE 1: E = A * B
    #   E: ni x nj   A: ni x nk   B: nk x nj
    # =========================================================
    xorq %r8, %r8                # r8 = i = 0
.Lp1_i:
    cmpq %r12, %r8
    jge  .Lp1_done

    # A_row = A + i*nk
    movq %r8, %rcx
    imulq %r14, %rcx
    movq 64(%rsp), %r10
    leaq (%r10, %rcx, 8), %r10   # r10 = A_row

    # E_row = E + i*nj
    movq %r8, %rcx
    imulq %r13, %rcx
    leaq (%rbp, %rcx, 8), %rax   # rax = E_row

    # Zero E_row (nj doubles) using AVX
    vmovupd %ymm0, %ymm0         # ymm0 = 0
    movq  %r13, %rcx
    xorq  %rdx, %rdx
.Lp1_zero:
    cmpq  %r13, %rdx
    jge   .Lp1_zero_done
    vmovupd %ymm0, (%rax, %rdx, 8)
    addq  $4, %rdx
    jmp   .Lp1_zero
.Lp1_zero_done:

    # Accumulate: for k, E_row[j] += A[i][k] * B[k][j]
    xorq %rdi, %rdi              # rdi = k = 0
.Lp1_k:
    cmpq %r14, %rdi
    jge  .Lp1_i_next

    vbroadcastsd (%r10, %rdi, 8), %ymm15

    movq %rdi, %rcx
    imulq %r13, %rcx
    movq 72(%rsp), %rsi
    leaq (%rsi, %rcx, 8), %rsi   # rsi = B_row

    xorq %rdx, %rdx
.Lp1_j:
    movq %r13, %rcx
    subq %rdx, %rcx
    jle  .Lp1_j_tail
    cmpq $4, %rcx
    jl   .Lp1_j_tail

    vmovupd (%rax, %rdx, 8), %ymm1
    vmulpd %ymm15, (%rsi, %rdx, 8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rax, %rdx, 8)
    addq $4, %rdx
    jmp  .Lp1_j

.Lp1_j_tail:
    cmpq %r13, %rdx
    jge  .Lp1_k_next
    movsd (%rax, %rdx, 8), %xmm1
    movsd (%rsi, %rdx, 8), %xmm2
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rax, %rdx, 8)
    incq %rdx
    jmp  .Lp1_j_tail

.Lp1_k_next:
    incq %rdi
    jmp  .Lp1_k

.Lp1_i_next:
    incq %r8
    jmp  .Lp1_i

.Lp1_done:

    # =========================================================
    # PHASE 2: F = C * D
    #   F: nj x nl   C: nj x nm   D: nm x nl
    # =========================================================
    xorq %r8, %r8                # r8 = i = 0
.Lp2_i:
    cmpq %r13, %r8               # i iterates over nj rows of F
    jge  .Lp2_done

    movq %r8, %rcx
    imulq %rbx, %rcx             # i * nm
    movq 88(%rsp), %r10
    leaq (%r10, %rcx, 8), %r10   # r10 = C_row

    movq %r8, %rcx
    imulq %r15, %rcx             # i * nl
    movq 80(%rsp), %rax
    leaq (%rax, %rcx, 8), %rax   # rax = F_row

    vmovupd %ymm0, %ymm0
    xorq %rdx, %rdx
.Lp2_zero:
    cmpq %r15, %rdx
    jge  .Lp2_zero_done
    vmovupd %ymm0, (%rax, %rdx, 8)
    addq $4, %rdx
    jmp  .Lp2_zero
.Lp2_zero_done:

    xorq %rdi, %rdi              # rdi = k = 0
.Lp2_k:
    cmpq %rbx, %rdi              # k iterates over nm
    jge  .Lp2_i_next

    vbroadcastsd (%r10, %rdi, 8), %ymm15

    movq %rdi, %rcx
    imulq %r15, %rcx             # k * nl
    movq 96(%rsp), %rsi
    leaq (%rsi, %rcx, 8), %rsi   # rsi = D_row

    xorq %rdx, %rdx
.Lp2_j:
    movq %r15, %rcx
    subq %rdx, %rcx
    jle  .Lp2_j_tail
    cmpq $4, %rcx
    jl   .Lp2_j_tail

    vmovupd (%rax, %rdx, 8), %ymm1
    vmulpd %ymm15, (%rsi, %rdx, 8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rax, %rdx, 8)
    addq $4, %rdx
    jmp  .Lp2_j

.Lp2_j_tail:
    cmpq %r15, %rdx
    jge  .Lp2_k_next
    movsd (%rax, %rdx, 8), %xmm1
    movsd (%rsi, %rdx, 8), %xmm2
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rax, %rdx, 8)
    incq %rdx
    jmp  .Lp2_j_tail

.Lp2_k_next:
    incq %rdi
    jmp  .Lp2_k

.Lp2_i_next:
    incq %r8
    jmp  .Lp2_i

.Lp2_done:

    # =========================================================
    # PHASE 3: G = E * F
    #   G: ni x nl   E: ni x nj   F: nj x nl
    # =========================================================
    xorq %r8, %r8                # r8 = i = 0
.Lp3_i:
    cmpq %r12, %r8               # i iterates over ni rows of G
    jge  .Lp3_done

    movq %r8, %rcx
    imulq %r13, %rcx             # i * nj
    leaq (%rbp, %rcx, 8), %r10   # r10 = E_row (rbp = E)

    movq %r8, %rcx
    imulq %r15, %rcx             # i * nl
    movq 104(%rsp), %rax
    leaq (%rax, %rcx, 8), %rax   # rax = G_row

    vmovupd %ymm0, %ymm0
    xorq %rdx, %rdx
.Lp3_zero:
    cmpq %r15, %rdx
    jge  .Lp3_zero_done
    vmovupd %ymm0, (%rax, %rdx, 8)
    addq $4, %rdx
    jmp  .Lp3_zero
.Lp3_zero_done:

    xorq %rdi, %rdi              # rdi = k = 0
.Lp3_k:
    cmpq %r13, %rdi              # k iterates over nj
    jge  .Lp3_i_next

    vbroadcastsd (%r10, %rdi, 8), %ymm15

    movq %rdi, %rcx
    imulq %r15, %rcx             # k * nl
    movq 80(%rsp), %rsi          # F
    leaq (%rsi, %rcx, 8), %rsi

    xorq %rdx, %rdx
.Lp3_j:
    movq %r15, %rcx
    subq %rdx, %rcx
    jle  .Lp3_j_tail
    cmpq $4, %rcx
    jl   .Lp3_j_tail

    vmovupd (%rax, %rdx, 8), %ymm1
    vmulpd %ymm15, (%rsi, %rdx, 8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rax, %rdx, 8)
    addq $4, %rdx
    jmp  .Lp3_j

.Lp3_j_tail:
    cmpq %r15, %rdx
    jge  .Lp3_k_next
    movsd (%rax, %rdx, 8), %xmm1
    movsd (%rsi, %rdx, 8), %xmm2
    mulsd %xmm15, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rax, %rdx, 8)
    incq %rdx
    jmp  .Lp3_j_tail

.Lp3_k_next:
    incq %rdi
    jmp  .Lp3_k

.Lp3_i_next:
    incq %r8
    jmp  .Lp3_i

.Lp3_done:

    addq $128, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
