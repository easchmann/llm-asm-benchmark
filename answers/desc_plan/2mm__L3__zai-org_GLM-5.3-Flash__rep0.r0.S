# mm2.S — D = beta*D + (alpha * A*B) * C
# A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (scratch), row-major.
#
# Two passes, AVX (256-bit, 4 doubles), scalar SSE-style (VEX) tails:
#   Pass 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
#   Pass 2: D[i][l]   = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]
# Vectorized over the output row, reduction operand broadcast scalar.
# Only v-prefixed (VEX) FP instructions; no AVX-512, no calls.

    .text
    .globl  mm2
    .type   mm2, @function
    .p2align 4
mm2:
    push    %rbp
    mov     %rsp, %rbp              # stack args: B=[rbp+16] C=[rbp+24] D=[rbp+32]
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              # ni
    mov     %rsi, %r12              # nj
    mov     %rdx, %r13              # nk
    mov     %rcx, %r14              # nl
    mov     %r8,  %r15              # tmp

    # alpha / beta copies (scalar for tails) and broadcasts (vector)
    vmovsd  %xmm0, %xmm6, %xmm6     # xmm6 = alpha
    vbroadcastsd %xmm0, %ymm3       # ymm3 = alpha
    vmovsd  %xmm1, %xmm7, %xmm7     # xmm7 = beta
    vbroadcastsd %xmm1, %ymm4       # ymm4 = beta

    mov     %r9,  %rax              # rax = A base (row-walking pointer)
    mov     %r12, %r9
    shl     $3,   %r9               # r9 = nj*8  (B row stride, tmp row stride, bytes)

# ===================== Pass 1: tmp = alpha * A*B =====================
    mov     %r15, %rdx              # rdx = tmp row 0
    mov     %rbx, %rsi              # i counter = ni
    .p2align 4
.Li1:
    xor     %rdi, %rdi              # rdi = in-row byte offset in tmp/B row
.Ljchk1:
    lea     31(%rdi), %rcx          # chunk fits iff rdi+32 <= r9
    cmp     %r9, %rcx
    jae     .Ljtail1
    .p2align 4
.Ljvec:
    vxorps  %ymm0, %ymm0, %ymm0     # accumulator
    xor     %rcx, %rcx              # byte offset of A[i][k] in A row
    mov     %r13, %r8               # k counter = nk
    mov     16(%rbp), %r11          # r11 = B base (row-walking pointer)
.Lk1:
    vbroadcastsd (%rax,%rcx), %ymm1     # A[i][k] broadcast
    vmovupd (%r11,%rdi), %ymm2          # B[k][j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     %r9,  %r11                  # next B row
    add     $8,   %rcx                  # next A element
    dec     %r8
    jnz     .Lk1
    vmulpd  %ymm3, %ymm0, %ymm0         # * alpha
    vmovupd %ymm0, (%rdx,%rdi)          # store tmp[i][j..j+3]
    add     $32,  %rdi
    jmp     .Ljchk1

    .p2align 4
.Ljtail1:
    mov     %r9,  %r10                  # tail bytes = r9 & 31  (0/8/16/24)
    and     $31,  %r10
    test    %r10, %r10
    jz      .Li1end
    .p2align 4
.Ljt1:
    vxorps  %xmm0, %xmm0, %xmm0     # scalar accumulator
    xor     %rcx, %rcx
    mov     %r13, %r8
    mov     16(%rbp), %r11
.Lkt1:
    vmovsd  (%rax,%rcx), %xmm1          # A[i][k]
    vmulsd  (%r11,%rdi), %xmm1, %xmm1   # * B[k][j]
    vaddsd  %xmm1, %xmm0, %xmm0
    add     %r9,  %r11
    add     $8,   %rcx
    dec     %r8
    jnz     .Lkt1
    vmulsd  %xmm6, %xmm0, %xmm0         # * alpha
    vmovsd  %xmm0, (%rdx,%rdi)
    add     $8,   %rdi
    sub     $8,   %r10
    jnz     .Ljt1
.Li1end:
    lea     (%rax,%r13,8), %rax         # next A row    (+ nk*8)
    lea     (%rdx,%r12,8), %rdx         # next tmp row  (+ nj*8)
    dec     %rsi
    jnz     .Li1

# ===================== Pass 2: D = beta*D + tmp*C =====================
    mov     %r14, %r9
    shl     $3,   %r9                   # r9 = nl*8 (C/D row stride, bytes)
    mov     %r15, %rax                  # rax = tmp row 0
    mov     32(%rbp), %rdx              # rdx = D base (row-walking pointer)
    mov     %rbx, %rsi                  # i counter = ni
    .p2align 4
.Li2:
    xor     %rdi, %rdi                  # rdi = in-row byte offset in D/C row
.Llchk:
    lea     31(%rdi), %rcx              # chunk fits iff rdi+32 <= r9
    cmp     %r9, %rcx
    jae     .Lltail
    .p2align 4
.Llvec:
    vmovupd (%rdx,%rdi), %ymm0          # D[i][l..l+3]
    vmulpd  %ymm4, %ymm0, %ymm0         # * beta
    xor     %rcx, %rcx                  # byte offset of tmp[i][j] in tmp row
    mov     %r12, %r8                   # j counter = nj
    mov     24(%rbp), %r11              # r11 = C base (row-walking pointer)
.Lj2:
    vbroadcastsd (%rax,%rcx), %ymm1     # tmp[i][j] broadcast
    vmovupd (%r11,%rdi), %ymm2          # C[j][l..l+3]
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     %r9,  %r11                  # next C row
    add     $8,   %rcx                  # next tmp element
    dec     %r8
    jnz     .Lj2
    vmovupd %ymm0, (%rdx,%rdi)          # store D[i][l..l+3]
    add     $32,  %rdi
    jmp     .Llchk

    .p2align 4
.Lltail:
    mov     %r9,  %r10                  # tail bytes = r9 & 31
    and     $31,  %r10
    test    %r10, %r10
    jz      .Li2end
    .p2align 4
.Llt:
    vmovsd  (%rdx,%rdi), %xmm0          # D[i][l]
    vmulsd  %xmm7, %xmm0, %xmm0         # * beta
    xor     %rcx, %rcx
    mov     %r12, %r8
    mov     24(%rbp), %r11
.Ljt2:
    vmovsd  (%rax,%rcx), %xmm1          # tmp[i][j]
    vmulsd  (%r11,%rdi), %xmm1, %xmm1   # * C[j][l]
    vaddsd  %xmm1, %xmm0, %xmm0
    add     %r9,  %r11
    add     $8,   %rcx
    dec     %r8
    jnz     .Ljt2
    vmovsd  %xmm0, (%rdx,%rdi)
    add     $8,   %rdi
    sub     $8,   %r10
    jnz     .Llt
.Li2end:
    lea     (%rax,%r12,8), %rax         # next tmp row (+ nj*8)
    lea     (%rdx,%r14,8), %rdx         # next D row   (+ nl*8)
    dec     %rsi
    jnz     .Li2

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   mm2, .-mm2
