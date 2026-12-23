# mm3: G = (A*B) * (C*D)
# A: ni x nk, B: nk x nj, C: nj x nm, D: nm x nl
# E (ni x nj) holds A*B, F (nj x nl) holds C*D, G (ni x nl) is output.
# All matrices row-major.

    .text
    .globl mm3
    .type  mm3, @function

mm3:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $64, %rsp

    # save sizes and E pointer
    mov  %rdi, (%rsp)          # ni
    mov  %rsi, 8(%rsp)         # nj
    mov  %rdx, 16(%rsp)        # nk
    mov  %rcx, 24(%rsp)        # nl
    mov  %r8,  32(%rsp)        # nm
    mov  %r9,  %r15            # E

    # ---- E = A * B ----  matmul(ni, nk, nj, A, B, E)
    mov  %rdx, %rsi            # rsi = nk
    mov  8(%rsp), %rdx         # rdx = nj
    mov  112(%rsp), %rcx       # A
    mov  120(%rsp), %r8        # B
    mov  %r15, %r9             # E
    call .Lmatmul

    # ---- F = C * D ----  matmul(nj, nm, nl, C, D, F)
    mov  8(%rsp), %rdi         # nj
    mov  32(%rsp), %rsi        # nm
    mov  24(%rsp), %rdx        # nl
    mov  136(%rsp), %rcx       # C
    mov  144(%rsp), %r8        # D
    mov  128(%rsp), %r9        # F
    call .Lmatmul

    # ---- G = E * F ----  matmul(ni, nj, nl, E, F, G)
    mov  (%rsp), %rdi          # ni
    mov  8(%rsp), %rsi         # nj (inner dim)
    mov  24(%rsp), %rdx        # nl
    mov  %r15, %rcx            # E
    mov  128(%rsp), %r8        # F
    mov  152(%rsp), %r9        # G
    call .Lmatmul

    add  $64, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

# ---------------------------------------------------------------------------
# Local leaf routine (no stack, only caller-saved registers used).
# Computes Out = A * B.
# Inputs:
#   rdi = ni (A rows)
#   rsi = kk (inner dimension, A cols / B rows)
#   rdx = nj (B cols = Out cols)
#   rcx = A (ni x kk)
#   r8  = B (kk x nj)
#   r9  = Out (ni x nj)
# Clobbers: rax, rbx, rdi, rsi, rdx, rcx, r8-r14, xmm0-xmm3.
# Algorithm: i-k-j with broadcast of A[i][k], vectorized axpy over rows.
# ---------------------------------------------------------------------------
.Lmatmul:
    xor  %eax, %eax            # i = 0
.Lrow:
    # r10 = Out + i*nj (row pointer into result)
    mov  %rax, %r10
    imul %rdx, %r10
    shl  $3, %r10
    add  %r9, %r10
    # rbx = A + i*kk (row pointer into A)
    mov  %rax, %rbx
    imul %rsi, %rbx
    shl  $3, %rbx
    add  %rcx, %rbx

    # zero row Out[i][0..nj)
    vxorpd %xmm0, %xmm0, %xmm0
    mov  %r10, %r14
    mov  %rdx, %r11
.Lzv:
    cmp  $4, %r11
    jb   .Lzt
    vmovupd %ymm0, (%r14)
    add  $32, %r14
    sub  $4, %r11
    jmp  .Lzv
.Lzt:
    test %r11, %r11
    jz   .Lzd
    vmovsd %xmm0, (%r14)
    add  $8, %r14
    dec  %r11
    jnz  .Lzt
.Lzd:

    # k loop over inner dimension
    mov  %r8, %r13             # r13 = running pointer into B (B + k*nj)
    xor  %r12, %r12            # k = 0
.Lkk:
    cmp  %rsi, %r12
    jae  .Lkd
    vbroadcastsd (%rbx), %ymm1 # ymm1 = A[i][k] in all lanes
    mov  %r10, %r14            # r14 = row pointer into Out
    mov  %rdx, %r11            # j counter
.Ljv:
    cmp  $4, %r11
    jb   .Ljt
    vmovupd (%r14), %ymm2
    vmovupd (%r13), %ymm3
    vmulpd %ymm3, %ymm1, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r14)
    add  $32, %r14
    add  $32, %r13
    sub  $4, %r11
    jmp  .Ljv
.Ljt:
    test %r11, %r11
    jz   .Ljd
    vmovsd (%r13), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%r14), %xmm2, %xmm2
    vmovsd %xmm2, (%r14)
    add  $8, %r13
    add  $8, %r14
    dec  %r11
    jnz  .Ljt
.Ljd:
    add  $8, %rbx              # next A[i][k]
    inc  %r12
    jmp  .Lkk
.Lkd:
    inc  %rax
    cmp  %rdi, %rax
    jb   .Lrow
    ret

    .size mm3, .-mm3
