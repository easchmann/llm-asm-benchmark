# mm2: tmp = alpha * A * B ; D = beta * D + tmp * C
#
# SysV AMD64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: [rsp+8]=B, [rsp+16]=C, [rsp+24]=D   (at entry, before any push)
#
# A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj, row-major.

.globl mm2
.text
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx      # ni
    mov %rsi, %rbp      # nj
    mov %rdx, %r12      # nk
    mov %rcx, %r13      # nl
    mov %r8,  %r14      # tmp
    mov %r9,  %r15      # A

    # after 6 pushes (48 bytes), original stack args shift by +48
    mov 56(%rsp), %rsi  # B
    mov 64(%rsp), %rdx  # C
    mov 72(%rsp), %rdi  # D

    movsd %xmm0, %xmm15 # alpha
    movsd %xmm1, %xmm14 # beta

    # ---------------- Stage 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ----------------
    mov %r15, %r9       # r9 = A row ptr (starts at A)
    mov %r14, %r10      # r10 = tmp row ptr (starts at tmp)
    xor %rax, %rax      # i = 0
.L1_i:
    cmp %rbx, %rax
    jge .L1_i_end

    xor %rcx, %rcx      # j = 0
.L1_j:
    cmp %rbp, %rcx
    jge .L1_j_end

    lea (%rsi,%rcx,8), %r11    # r11 = &B[0][j]
    xorpd %xmm0, %xmm0
    xor %r8, %r8                # k = 0
.L1_k:
    cmp %r12, %r8
    jge .L1_k_end
    movsd (%r9,%r8,8), %xmm1    # A[i][k]
    movsd (%r11), %xmm2         # B[k][j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r8
    lea (%r11,%rbp,8), %r11     # advance by nj*8 bytes -> B[k+1][j]
    jmp .L1_k
.L1_k_end:
    mulsd %xmm15, %xmm0         # alpha * sum
    movsd %xmm0, (%r10,%rcx,8)  # tmp[i][j]
    inc %rcx
    jmp .L1_j
.L1_j_end:
    lea (%r9,%r12,8), %r9       # advance A row ptr by nk*8
    lea (%r10,%rbp,8), %r10     # advance tmp row ptr by nj*8
    inc %rax
    jmp .L1_i
.L1_i_end:

    # ---------------- Stage 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l] ----------------
    mov %r14, %r9       # r9 = tmp row ptr (starts at tmp)
    mov %rdi, %r10       # r10 = D row ptr (starts at D)
    xor %rax, %rax       # i = 0
.L2_i:
    cmp %rbx, %rax
    jge .L2_i_end

    xor %rcx, %rcx        # l = 0
.L2_l:
    cmp %r13, %rcx
    jge .L2_l_end

    lea (%rdx,%rcx,8), %r11    # r11 = &C[0][l]
    xorpd %xmm0, %xmm0
    xor %r8, %r8                # j = 0
.L2_j:
    cmp %rbp, %r8
    jge .L2_j_end
    movsd (%r9,%r8,8), %xmm1    # tmp[i][j]
    movsd (%r11), %xmm2         # C[j][l]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %r8
    lea (%r11,%r13,8), %r11     # advance by nl*8 bytes -> C[j+1][l]
    jmp .L2_j
.L2_j_end:
    movsd (%r10,%rcx,8), %xmm1  # D[i][l]
    mulsd %xmm14, %xmm1         # beta * D[i][l]
    addsd %xmm1, %xmm0          # + sum
    movsd %xmm0, (%r10,%rcx,8)  # store D[i][l]
    inc %rcx
    jmp .L2_l
.L2_l_end:
    lea (%r9,%rbp,8), %r9       # advance tmp row ptr by nj*8
    lea (%r10,%r13,8), %r10     # advance D row ptr by nl*8
    inc %rax
    jmp .L2_i
.L2_i_end:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
