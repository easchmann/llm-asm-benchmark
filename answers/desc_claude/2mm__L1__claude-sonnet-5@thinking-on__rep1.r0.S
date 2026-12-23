# mm2: tmp = alpha * A * B ;  D = beta * D + tmp * C
# Sizes: A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj
# All matrices row-major.
#
# SysV AMD64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   r8  = tmp, r9 = A
#   xmm0 = alpha, xmm1 = beta
#   stack: [rsp+8]=B, [rsp+16]=C, [rsp+24]=D  (at entry, before any push)

    .text
    .globl mm2
    .type mm2, @function

mm2:
    # grab the stack arguments before we push anything
    mov     8(%rsp), %r10        # B
    mov     16(%rsp), %r11       # C
    mov     24(%rsp), %rax       # D

    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    sub     $96, %rsp

    # local frame layout (relative to current rsp):
    # 0  : ni
    # 8  : nj
    # 16 : nk
    # 24 : nl
    # 32 : tmp
    # 40 : A
    # 48 : B
    # 56 : C
    # 64 : D
    # 72 : alpha
    # 80 : beta

    mov     %rdi, 0(%rsp)
    mov     %rsi, 8(%rsp)
    mov     %rdx, 16(%rsp)
    mov     %rcx, 24(%rsp)
    mov     %r8,  32(%rsp)
    mov     %r9,  40(%rsp)
    mov     %r10, 48(%rsp)
    mov     %r11, 56(%rsp)
    mov     %rax, 64(%rsp)
    movsd   %xmm0, 72(%rsp)
    movsd   %xmm1, 80(%rsp)

    # ================= loop 1: tmp = alpha * A * B =================
    mov     0(%rsp), %r12         # ni
    mov     8(%rsp), %r13         # nj
    mov     16(%rsp), %r14        # nk
    mov     32(%rsp), %rbx        # tmp row ptr
    mov     40(%rsp), %r9         # A row ptr
    mov     48(%rsp), %r10        # B base ptr
    movsd   72(%rsp), %xmm2       # alpha

    xor     %r15, %r15            # i = 0
.L1_i:
    cmp     %r12, %r15
    jge     .L1_end_i

    xor     %rsi, %rsi            # j = 0
.L1_j:
    cmp     %r13, %rsi
    jge     .L1_end_j

    xorpd   %xmm0, %xmm0          # sum = 0
    mov     %r9, %rdi             # A[i][*]
    lea     (%r10,%rsi,8), %rdx   # &B[0][j]
    xor     %rcx, %rcx            # k = 0
.L1_k:
    cmp     %r14, %rcx
    jge     .L1_end_k

    movsd   (%rdi), %xmm1         # A[i][k]
    movsd   (%rdx), %xmm3         # B[k][j]
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0

    add     $8, %rdi
    lea     (%rdx,%r13,8), %rdx   # advance by nj (B row stride)
    inc     %rcx
    jmp     .L1_k
.L1_end_k:

    mulsd   %xmm2, %xmm0          # alpha * sum
    movsd   %xmm0, (%rbx,%rsi,8)  # tmp[i][j]

    inc     %rsi
    jmp     .L1_j
.L1_end_j:

    lea     (%rbx,%r13,8), %rbx   # tmp += nj
    lea     (%r9,%r14,8), %r9     # A += nk
    inc     %r15
    jmp     .L1_i
.L1_end_i:

    # ================= loop 2: D = beta*D + tmp*C =================
    mov     0(%rsp), %r12         # ni
    mov     8(%rsp), %r13         # nj (k bound, tmp row stride)
    mov     24(%rsp), %r14        # nl (j bound, C row stride, D row stride)
    mov     32(%rsp), %rbx        # tmp row ptr
    mov     56(%rsp), %r10        # C base ptr
    mov     64(%rsp), %r9         # D row ptr
    movsd   80(%rsp), %xmm2       # beta

    xor     %r15, %r15            # i = 0
.L2_i:
    cmp     %r12, %r15
    jge     .L2_end_i

    xor     %rsi, %rsi            # j = 0
.L2_j:
    cmp     %r14, %rsi
    jge     .L2_end_j

    xorpd   %xmm0, %xmm0          # sum = 0
    mov     %rbx, %rdi            # tmp[i][*]
    lea     (%r10,%rsi,8), %rdx   # &C[0][j]
    xor     %rcx, %rcx            # k = 0
.L2_k:
    cmp     %r13, %rcx
    jge     .L2_end_k

    movsd   (%rdi), %xmm1         # tmp[i][k]
    movsd   (%rdx), %xmm3         # C[k][j]
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0

    add     $8, %rdi
    lea     (%rdx,%r14,8), %rdx   # advance by nl (C row stride)
    inc     %rcx
    jmp     .L2_k
.L2_end_k:

    movsd   (%r9,%rsi,8), %xmm1   # D[i][j]
    mulsd   %xmm2, %xmm1          # beta * D[i][j]
    addsd   %xmm0, %xmm1          # + sum
    movsd   %xmm1, (%r9,%rsi,8)

    inc     %rsi
    jmp     .L2_j
.L2_end_j:

    lea     (%rbx,%r13,8), %rbx   # tmp row += nj
    lea     (%r9,%r14,8), %r9     # D row += nl
    inc     %r15
    jmp     .L2_i
.L2_end_i:

    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mm2, .-mm2
