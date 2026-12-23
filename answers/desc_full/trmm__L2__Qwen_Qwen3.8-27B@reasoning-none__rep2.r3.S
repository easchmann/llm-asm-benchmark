    .text
    .globl trmm
    .type trmm, @function

trmm:
    movq    r12, rdi         # r12 = m
    movq    r13, rsi         # r13 = n
    movq    r14, rdx         # r14 = A
    movq    r15, rcx         # r15 = B
    movsd   xmm1, xmm0       # xmm1 = alpha

    test    r12, r12
    je      .Ldone
    test    r13, r13
    je      .Ldone

    movq    rax, r12
    dec     rax              # rax = m-1

.Louter:
    # rax = i
    movq    rdx, rax
    imulq   rdx, r13
    lea     rdx, [r15 + rdx*8]  # rdx = &B[i]

    xorq    rcx, rcx
.Lscale:
    cmpq    rcx, r13
    jge     .Lscale_end
    movsd   xmm2, [rdx + rcx*8]
    mulsd   xmm2, xmm1
    movsd   [rdx + rcx*8], xmm2
    incq    rcx
    jmp     .Lscale
.Lscale_end:

    movq    r8, rax
    incq    r8
.Ljloop:
    cmpq    r8, r12
    jge     .Ljloop_end

    # Load A[j][i] where j > i
    # A is m x m, element (j, i) is at j*m + i
    movq    r9, r8
    imulq   r9, r12
    addq    r9, rax
    movsd   xmm2, [r14 + r9*8]
    mulsd   xmm2, xmm1

    # B[j] row pointer
    movq    r9, r8
    imulq   r9, r13
    lea     r9, [r15 + r9*8]

    xorq    r10d, r10d
.Lkloop:
    cmpq    r10, r13
    jge     .Lkloop_end
    movsd   xmm3, [r9 + r10*8]
    mulsd   xmm3, xmm2
    movsd   xmm4, [rdx + r10*8]
    addsd   xmm4, xmm3
    movsd   [rdx + r10*8], xmm4
    incq    r10
    jmp     .Lkloop
.Lkloop_end:

    incq    r8
    jmp     .Ljloop
.Ljloop_end:

    decq    rax
    cmpq    rax, -1
    jne     .Louter

.Ldone:
    ret
    .size trmm, .-trmm
