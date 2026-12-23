# trmm: B = alpha * A^T * B, in-place on B.
# A: m x m unit lower triangular, row-major; only A(k,i) with k > i is read.
# B: m x n row-major, read/modified/written in place.
#
# Result row i:  B(i,:) = alpha * ( B_orig(i,:) + sum_{k>i} A(k,i) * B_orig(k,:) )
#
# In-place algorithm:
#   Phase 1: scale every row of B by alpha.
#   Phase 2: for i = 0 .. m-2, k = i+1 .. m-1:
#              B(i,:) += A(k,i) * B(k,:)
# Romancorrectness: when step i runs, rows k > i have only been touched by
# phase 1 (they hold alpha*B_orig(k,:)), and dest row i holds alpha*B_orig(i,:),
# so the sum telescopes to the exact result. Rows < i are final and never read.

    .text
    .globl trmm
    .type trmm, @function
    .p2align 4
trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              # rbx = m
    mov     %rdx, %r13              # r13 = A
    mov     %rcx, %r14              # r14 = B
    mov     %rsi, %r15
    shl     $3, %r15                # r15 = 8*n (B row stride, bytes)
    vbroadcastsd %xmm0, %ymm15    # ymm15 = alpha in all 4 lanes
    vmovapd %xmm0, %xmm2            # xmm2 = scalar alpha

# ================= Phase 1: B(i,:) *= alpha for i = 0 .. m-1 ================
    xor     %r12, %r12              # i = 0
.Lp1_row:
    mov     %r12, %rax
    imul    %r15, %rax              # i * 8n
    add     %r14, %rax              # &B(i,0)
    mov     %rax, %r9               # running pointer into this row
    mov     %rsi, %r8
    shr     $2, %r8                 # floor(n/4) 32-byte blocks
    test    %r8, %r8
    jz      .Lp1_tail
.Lp1_vec:
    vmovupd (%r9), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    add     $32, %r9
    dec     %r8
    jnz     .Lp1_vec
.Lp1_tail:
    # r9 now points exactly at element 4*floor(n/4): the scalar tail start
    mov     %rsi, %r8
    and     $3, %r8                 # n mod 4 tail elements
    jz      .Lp1_next
.Lp1_tloop:
    vmovsd  (%r9), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9)
    add     $8, %r9
    dec     %r8
    jnz     .Lp1_tloop
.Lp1_next:
    inc     %r12
    cmp     %rbx, %r12              # while i < m
    jb      .Lp1_row

# ================= Phase 2: B(i,:) += A(k,i) * B(k,:) =======================
    mov     %rbx, %rbp
    dec     %rbp                    # rbp = m - 1 (last dest row index)
    jz      .Ldone                  # m == 1: nothing to do
    xor     %r12, %r12              # i = 0
.Lp2_i:
    mov     %r12, %rax
    imul    %r15, %rax              # i * 8n
    add     %r14, %rax
    mov     %rax, %rdi              # rdi = &B(i,0), fixed for this i step
    lea     1(%r12), %r10           # k = i + 1
.Lp2_k:
    mov     %r10, %rax
    imul    %r15, %rax              # k * 8n
    add     %r14, %rax
    mov     %rax, %r11              # r11 = &B(k,0), source row base
    mov     %r10, %rax
    imul    %rbx, %rax              # k * m
    add     %r12, %rax              # k*m + i
    shl     $3, %rax
    add     %r13, %rax              # rax = &A(k,i)  (strictly lower part)
    vbroadcastsd (%rax), %ymm4    # ymm4 = A(k,i) in all lanes (low lane = A(k,i))
    mov     %rsi, %r8
    shr     $2, %r8                 # floor(n/4) 32-byte blocks
    xor     %r9, %r9                # byte offset within the row
    test    %r8, %r8
    jz      .Lp2_tail
.Lp2_vec:
    vmovupd (%rdi,%r9), %ymm0
    vmovupd (%r11,%r9), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%r9)
    add     $32, %r9
    dec     %r8
    jnz     .Lp2_vec
.Lp2_tail:
    # r9 now equals 32*floor(n/4) bytes = offset of the scalar tail
    mov     %rsi, %r8
    and     $3, %r8                 # n mod 4 tail elements
    jz      .Lp2_nextk
.Lp2_tloop:
    vmovsd  (%rdi,%r9), %xmm0       # dest element
    vmovsd  (%r11,%r9), %xmm1       # source element
    vmulsd  %xmm4, %xmm0, %xmm0     # dest * A(k,i)
    vaddsd  %xmm1, %xmm0, %xmm0     # + source
    vmovsd  %xmm0, (%rdi,%r9)
    add     $8, %r9
    dec     %r8
    jnz     .Lp2_tloop
.Lp2_nextk:
    inc     %r10
    cmp     %rbx, %r10              # while k < m
    jb      .Lp2_k
.Lp2_nexti:
    inc     %r12
    cmp     %rbp, %r12              # while i < m-1
    jb      .Lp2_i

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
