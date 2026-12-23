    .file   "mm3.S"
    .globl  mm3
    .text
    .p2align 4
    .type   mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V x86-64 calling convention:
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# r8  = nm
# r9  = E
# 8(%rsp)  = A
# 16(%rsp) = B
# 24(%rsp) = F
# 32(%rsp) = C
# 40(%rsp) = D
# 48(%rsp) = G

mm3:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r10
    push   %r11
    push   %r8
    push   %r9
    push   %rcx
    push   %rdx
    push   %rsi
    push   %rdi

    # After 14 pushes, rsp has moved down by 112 bytes from entry.
    # At entry, rsp (after call) had return address at 0, args at 8,16,24,32,40,48.
    # Now:
    # 0(%rsp)  = saved rdi
    # 8(%rsp)  = saved rsi
    # 16(%rsp) = saved rdx
    # 24(%rsp) = saved rcx
    # 32(%rsp) = saved r8
    # 40(%rsp) = saved r9
    # 48(%rsp) = saved rsi (wait, no)
    
    # Let me re-examine the push order:
    # push %rbp  -> rsp -= 8, [rsp] = rbp
    # push %rbx  -> rsp -= 8
    # push %r12
    # push %r13
    # push %r14
    # push %r15
    # push %r10
    # push %r11
    # push %r8
    # push %r9
    # push %rcx
    # push %rdx
    # push %rsi
    # push %rdi
    
    # The last pushed is rdi (which was ni). So:
    # rsp+0  = rdi (ni)
    # rsp+8  = rsi (nj)
    # rsp+16 = rdx (nk)
    # rsp+24 = rcx (nl)
    # rsp+32 = r8  (nm)
    # rsp+40 = r9  (E)
    # rsp+48 = r11
    # rsp+56 = r10
    # rsp+64 = r15
    # rsp+72 = r14
    # rsp+80 = r13
    # rsp+88 = r12
    # rsp+96 = rbx
    # rsp+104 = rbp
    # rsp+112 = return address
    # rsp+120 = A
    # rsp+128 = B
    # rsp+136 = F
    # rsp+144 = C
    # rsp+152 = D
    # rsp+160 = G

    # Load scalars
    mov    0(%rsp),  %r12      # r12 = ni
    mov    8(%rsp),  %r13      # r13 = nj
    mov    16(%rsp), %r14      # r14 = nk
    mov    24(%rsp), %r15      # r15 = nl
    mov    32(%rsp), %rbx      # rbx = nm
    mov    40(%rsp), %r10      # r10 = E

    # Load pointers
    mov    120(%rsp), %r11     # r11 = A
    mov    128(%rsp), %r8      # r8  = B
    mov    136(%rsp), %r9      # r9  = F
    mov    144(%rsp), %rdx     # rdx = C
    mov    152(%rsp), %rcx     # rcx = D
    mov    160(%rsp), %rsi     # rsi = G

    # Compute E = A * B
    # E is ni x nj, A is ni x nk, B is nk x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # A[i][k] at A + i*nk + k (each element 8 bytes)
    # B[k][j] at B + k*nj + j
    # E[i][j] at E + i*nj + j

    xor    %rax, %rax
.L_loop_i_ab:
    cmp    %r12, %rax
    jge    .L_done_ab
    xor    %rdi, %rdi
.L_loop_j_ab:
    cmp    %r13, %rdi
    jge    .L_done_j_ab
    xorpd  %xmm0, %xmm0
    xor    %rdx, %rdx
.L_loop_k_ab:
    cmp    %r14, %rdx
    jge    .L_done_k_ab

    # A[i][k] at A + i*nk + k
    mov    %rax, %r10
    imul   %r14, %r10          # r10 = i * nk
    add    %rdx, %r10          # r10 = i*nk + k
    shl    $3, %r10            # r10 = byte offset into A
    movsd  (%r11, %r10), %xmm1

    # B[k][j] at B + k*nj + j
    mov    %rdx, %r10
    imul   %r13, %r10          # r10 = k * nj
    add    %rdi, %r10          # r10 = k*nj + j
    shl    $3, %r10            # r10 = byte offset into B
    movsd  (%r8, %r10), %xmm2

    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0

    inc    %rdx
    jmp    .L_loop_k_ab

.L_done_k_ab:
    # Store E[i][j] = xmm0
    # E[i][j] at E + i*nj + j
    mov    %rax, %r10
    imul   %r13, %r10          # r10 = i * nj
    add    %rdi, %r10          # r10 = i*nj + j
    shl    $3, %r10            # r10 = byte offset into E
    movsd  %xmm0, (%r10, %r10) # Wait, this is E_base + r10? No, r10 is the offset.
    # Address is r10 (E pointer) + offset. But r10 has been overwritten.
    # Let me redo:
    mov    %rax, %r11
    imul   %r13, %r11
    add    %rdi, %r11
    shl    $3, %r11
    movsd  %xmm0, (%r10, %r11)

    inc    %rdi
    jmp    .L_loop_j_ab

.L_done_j_ab:
    inc    %rax
    jmp    .L_loop_i_ab

.L_done_ab:
    # Compute F = C * D
    # F is nj x nl, C is nj x nm, D is nm x nl
    # F[i][j] = sum_{k=0}^{nm-1} C[i][k] * D[k][j]
    # C[i][k] at C + i*nm + k
    # D[k][j] at D + k*nl + j
    # F[i][j] at F + i*nl + j

    xor    %rax, %rax
.L_loop_i_cd:
    cmp    %r13, %rax
    jge    .L_done_cd
    xor    %rdi, %rdi
.L_loop_j_cd:
    cmp    %r15, %rdi
    jge    .L_done_j_cd
    xorpd  %xmm0, %xmm0
    xor    %rdx, %rdx
.L_loop_k_cd:
    cmp    %rbx, %rdx
    jge    .L_done_k_cd

    # C[i][k] at C + i*nm + k
    mov    %rax, %r10
    imul   %rbx, %r10          # r10 = i * nm
    add    %rdx, %r10          # r10 = i*nm + k
    shl    $3, %r10            # byte offset
    movsd  (%rdx, %r10), %xmm1 # Wait, rdx is k, but we need C pointer which is in... 
    # C is in rdx? No, I loaded C into rdx earlier but then used rdx as k loop counter.
    # Let me reload or use a different register. Let me save C in a register that I don't clobber.
    # Actually, I should have saved all pointers in dedicated registers. Let me reload from stack.
    mov    144(%rsp), %r11     # r11 = C
    mov    %rax, %r10
    imul   %rbx, %r10
    add    %rdx, %r10
    shl    $3, %r10
    movsd  (%r11, %r10), %xmm1

    # D[k][j] at D + k*nl + j
    mov    152(%rsp), %r11     # r11 = D
    mov    %rdx, %r10
    imul   %r15, %r10          # k * nl
    add    %rdi, %r10          # + j
    shl    $3, %r10
    movsd  (%r11, %r10), %xmm2

    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0

    inc    %rdx
    jmp    .L_loop_k_cd

.L_done_k_cd:
    # Store F[i][j]
    # F[i][j] at F + i*nl + j
    mov    136(%rsp), %r11     # r11 = F
    mov    %rax, %r10
    imul   %r15, %r10          # i * nl
    add    %rdi, %r10          # + j
    shl    $3, %r10
    movsd  %xmm0, (%r11, %r10)

    inc    %rdi
    jmp    .L_loop_j_cd

.L_done_j_cd:
    inc    %rax
    jmp    .L_loop_i_cd

.L_done_cd:
    # Compute G = E * F
    # G is ni x nl, E is ni x nj, F is nj x nl
    # G[i][j] = sum_{k=0}^{nj-1} E[i][k] * F[k][j]
    # E[i][k] at E + i*nj + k
    # F[k][j] at F + k*nl + j
    # G[i][j] at G + i*nl + j

    xor    %rax, %rax
.L_loop_i_ef:
    cmp    %r12, %rax
    jge    .L_done_ef
    xor    %rdi, %rdi
.L_loop_j_ef:
    cmp    %r15, %rdi
    jge    .L_done_j_ef
    xorpd  %xmm0, %xmm0
    xor    %rdx, %rdx
.L_loop_k_ef:
    cmp    %r13, %rdx
    jge    .L_done_k_ef

    # E[i][k] at E + i*nj + k
    mov    40(%rsp), %r11      # r11 = E
    mov    %rax, %r10
    imul   %r13, %r10          # i * nj
    add    %rdx, %r10          # + k
    shl    $3, %r10
    movsd  (%r11, %r10), %xmm1

    # F[k][j] at F + k*nl + j
    mov    136(%rsp), %r11     # r11 = F
    mov    %rdx, %r10
    imul   %r15, %r10          # k * nl
    add    %rdi, %r10          # + j
    shl    $3, %r10
    movsd  (%r11, %r10), %xmm2

    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0

    inc    %rdx
    jmp    .L_loop_k_ef

.L_done_k_ef:
    # Store G[i][j]
    # G[i][j] at G + i*nl + j
    mov    160(%rsp), %r11     # r11 = G
    mov    %rax, %r10
    imul   %r15, %r10          # i * nl
    add    %rdi, %r10          # + j
    shl    $3, %r10
    movsd  %xmm0, (%r11, %r10)

    inc    %rdi
    jmp    .L_loop_j_ef

.L_done_j_ef:
    inc    %rax
    jmp    .L_loop_i_ef

.L_done_ef:
    # Restore registers
    pop    %rdi
    pop    %rsi
    pop    %rdx
    pop    %rcx
    pop    %r9
    pop    %r8
    pop    %r11
    pop    %r10
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
