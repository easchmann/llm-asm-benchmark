# mm3.S - computes E = A*B, F = C*D, G = E*F (3mm kernel)
# x86-64 Linux, System V ABI, GNU as (AT&T syntax). Scalar SSE2 only.
# Accumulation order matches the reference (acc starts at 0.0, adds
# A*B terms in increasing k, no FMA), so results are bit-identical.

    .text
    .globl mm3
    .type  mm3, @function

# Generic row-major matrix product:
#   OUT[M x N] = X[M x K] * Y[K x N]
# Args (memory operands or registers):
#   mval = M, nval = N, kval = K, xval = X ptr, yval = Y ptr, oval = OUT ptr
#
# Register use inside the macro:
#   rdi = M (i count limit), rsi = N (j count limit), rdx = K (k limit)
#   r8  = N*8 (byte stride of Y rows), r9 = K*8 (byte stride of X rows)
#   r10 = X row start for current i, r11 = OUT row start for current i
#   r12 = Y base, rbx = Y column start for current j
#   r13 = i, r14 = j, r15 = k, rcx = Y pointer for inner k loop
#   xmm0 = accumulator, xmm1 = temporary product

    .macro MATMUL mval, nval, kval, xval, yval, oval
    mov  \mval, %rdi
    mov  \nval, %rsi
    mov  \kval, %rdx
    mov  %rsi, %r8
    shl  $3, %r8
    mov  %rdx, %r9
    shl  $3, %r9
    mov  \xval, %r10
    mov  \oval, %r11
    mov  \yval, %r12
    xor  %r13d, %r13d
.Li\@:
    mov  %r12, %rbx
    xor  %r14d, %r14d
.Lj\@:
    xorpd %xmm0, %xmm0
    xor  %r15d, %r15d
    mov  %rbx, %rcx
.Lk\@:
    movsd (%r10,%r15,8), %xmm1
    mulsd (%rcx), %xmm1
    addsd %xmm1, %xmm0
    add  %r8, %rcx
    inc  %r15
    cmp  %rdx, %r15
    jb   .Lk\@
    movsd %xmm0, (%r11,%r14,8)
    add  $8, %rbx
    inc  %r14
    cmp  %rsi, %r14
    jb   .Lj\@
    add  %r9, %r10
    add  %r8, %r11
    inc  %r13
    cmp  %rdi, %r13
    jb   .Li\@
    .endm

mm3:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $56, %rsp                  # local space for scalar args

    # Save integer args: ni, nj, nk, nl, nm, E
    mov  %rdi, 0(%rsp)              # ni
    mov  %rsi, 8(%rsp)              # nj
    mov  %rdx, 16(%rsp)             # nk
    mov  %rcx, 24(%rsp)             # nl
    mov  %r8,  32(%rsp)             # nm
    mov  %r9,  40(%rsp)             # E

    # Stack args after prologue (96 bytes below entry rsp):
    #   A = 104(%rsp), B = 112(%rsp), F = 120(%rsp),
    #   C = 128(%rsp), D = 136(%rsp), G = 144(%rsp)

    # Stage 1: E[ni x nj] = A[ni x nk] * B[nk x nj]
    MATMUL 0(%rsp), 8(%rsp), 16(%rsp), 104(%rsp), 112(%rsp), 40(%rsp)

    # Stage 2: F[nj x nl] = C[nj x nm] * D[nm x nl]
    MATMUL 8(%rsp), 24(%rsp), 32(%rsp), 128(%rsp), 136(%rsp), 120(%rsp)

    # Stage 3: G[ni x nl] = E[ni x nj] * F[nj x nl]
    MATMUL 0(%rsp), 24(%rsp), 8(%rsp), 40(%rsp), 120(%rsp), 144(%rsp)

    add  $56, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
