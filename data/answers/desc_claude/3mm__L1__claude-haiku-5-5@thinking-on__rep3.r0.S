    .text
    .globl mm3
    .type mm3, @function

# MATMUL Mo, No, Ko, Xo, Yo, Oo
#   Computes Out[M x N] = X[M x K] * Y[K x N], all row-major, double precision.
#   Each argument is a byte offset from %rsp of a long value in the local frame.
#   Clobbers rax-r15 except rbp; callee-saved registers are saved in the prologue.
.macro MATMUL Mo, No, Ko, Xo, Yo, Oo
    mov \No(%rsp), %r8
    shl $3, %r8              # r8  = N*8   (stride between rows of Y)
    mov \Ko(%rsp), %r9
    shl $3, %r9              # r9  = K*8   (stride between rows of X)
    mov \Xo(%rsp), %r10      # r10 = start of current row of X
    mov \Oo(%rsp), %r11      # r11 = output pointer (written sequentially)
    xor %ebx, %ebx           # rbx = i = 0
.Lfi\@:
    cmp \Mo(%rsp), %rbx
    jge .Lfdone\@
    mov \Yo(%rsp), %r14      # r14 = &Y[0][j], starts at column 0
    xor %r12d, %r12d         # r12 = j = 0
.Lfj\@:
    cmp \No(%rsp), %r12
    jge .Lfje\@
    mov %r14, %r15           # r15 = &Y[0][j]
    xor %r13d, %r13d         # r13 = k = 0
    pxor %xmm0, %xmm0        # xmm0 = accumulator
.Lfk\@:
    cmp \Ko(%rsp), %r13
    jge .Lfke\@
    movsd (%r10,%r13,8), %xmm1   # X[i][k]
    mulsd (%r15), %xmm1          # * Y[k][j]
    addsd %xmm1, %xmm0
    add %r8, %r15                # advance to Y[k+1][j]
    inc %r13
    jmp .Lfk\@
.Lfke\@:
    movsd %xmm0, (%r11)          # Out[i][j]
    add $8, %r11
    add $8, %r14                 # next column of Y
    inc %r12
    jmp .Lfj\@
.Lfje\@:
    add %r9, %r10                # next row of X
    inc %rbx
    jmp .Lfi\@
.Lfdone\@:
.endm

mm3:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp

    # Local frame layout:
    #   0 ni, 8 nj, 16 nk, 24 nl, 32 nm, 40 E, 48 A, 56 B,
    #   64 F, 72 C, 80 D, 88 G
    mov %rdi, 0(%rsp)
    mov %rsi, 8(%rsp)
    mov %rdx, 16(%rsp)
    mov %rcx, 24(%rsp)
    mov %r8,  32(%rsp)
    mov %r9,  40(%rsp)

    # Stack arguments: after 5 pushes and sub $128, the 7th argument (A)
    # is at 176(%rsp), and each following argument is 8 bytes further.
    mov 176(%rsp), %rax
    mov %rax, 48(%rsp)       # A
    mov 184(%rsp), %rax
    mov %rax, 56(%rsp)       # B
    mov 192(%rsp), %rax
    mov %rax, 64(%rsp)       # F
    mov 200(%rsp), %rax
    mov %rax, 72(%rsp)       # C
    mov 208(%rsp), %rax
    mov %rax, 80(%rsp)       # D
    mov 216(%rsp), %rax
    mov %rax, 88(%rsp)       # G

    # E[ni x nj] = A[ni x nk] * B[nk x nj]
    MATMUL 0, 8, 16, 48, 56, 40

    # F[nj x nl] = C[nj x nm] * D[nm x nl]
    MATMUL 8, 24, 32, 72, 80, 64

    # G[ni x nl] = E[ni x nj] * F[nj x nl]
    MATMUL 0, 24, 8, 40, 64, 88

    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
