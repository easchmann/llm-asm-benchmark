    .text
    .globl syrk
    .type syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    pushq   %rbx

    movq    %rsi, %rbx
    andq    $-4, %rbx               # rbx = m & -4  (vector-part bound)

    movq    %rdx, %r9               # r9  = pointer to current row of C
    xorq    %edx, %edx              # rdx = i = 0
    movq    %rcx, %r8               # r8  = pointer to row i of A

.Lrow:
    cmpq    %rdi, %rdx
    jge     .Ldone                  # while i < n

    movq    %rcx, %r10              # r10 = pointer to row j of A (restart at row 0)
    xorq    %r11d, %r11d            # j = 0

.Lcol:
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator = 0 (full ymm!)
    xorq    %eax, %eax              # k = 0

.Lvec:                              # vector part: k < (m & -4), step 4
    cmpq    %rbx, %rax
    jge     .Lvecdone
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lvec
.Lvecdone:
    # horizontal sum of the 4 lanes of ymm2 into xmm2[0]
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Ltail:                             # scalar tail: k < m
    cmpq    %rsi, %rax
    jge     .Ltaildone
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .Ltail
.Ltaildone:
    # C[i][j] = beta * C[i][j] + alpha * dot
    vmulsd  %xmm0, %xmm2, %xmm2         # alpha * dot
    vmulsd  (%r9,%r11,8), %xmm1, %xmm3  # beta * C[i][j]
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)

    leaq    (%r10,%rsi,8), %r10     # next row j of A
    incq    %r11
    cmpq    %rdx, %r11
    jle     .Lcol                   # while j <= i (lower triangle incl. diagonal)

    leaq    (%r9,%rdi,8), %r9       # next row of C
    leaq    (%r8,%rsi,8), %r8       # next row i of A
    incq    %rdx
    jmp     .Lrow

.Ldone:
    popq    %rbx
    vzeroupper
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
