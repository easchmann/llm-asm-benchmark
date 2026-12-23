# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i][j] * x[j]  (lower triangular, row-major).
#
# System V AMD64:  rdi = n, rsi = L, rdx = x, rcx = y
#
# Strategy: for every row, a dot product of the valid prefix (length i+1)
# of the row with x. Vector part uses 256-bit AVX with two accumulators,
# the remaining 0..3 diagonal elements are done with scalar AVX ops.

    .text
    .p2align 4
    .globl trmv
    .type trmv, @function
trmv:
    xor     %r8d, %r8d              # i = 0 (row index)

.Lrow_loop:
    cmp     %rdi, %r8
    jge     .Ldone

    # rax = L + i*n  (element index), then convert to byte offset
    mov     %r8, %rax
    imul    %rdi, %rax
    shl     $3, %rax
    add     %rsi, %rax              # rax -> start of row i

    lea     1(%r8), %r9             # r9 = i + 1 = number of valid elements
    mov     %r9, %r10
    and     $-4, %r10               # r10 = full 4-element blocks (elements)

    vxorpd  %ymm0, %ymm0, %ymm0     # acc0
    vxorpd  %ymm1, %ymm1, %ymm1     # acc1
    xor     %r11d, %r11d            # j = 0 (number of elements consumed)

.Lvec8:
    mov     %r10, %r12
    sub     %r11, %r12              # r12 = remaining full elements
    cmp     $8, %r12
    jb      .Lvec4

    vmovupd (%rax,%r11,8), %ymm2
    vmovupd 32(%rax,%r11,8), %ymm3
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vmulpd  32(%rdx,%r11,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $8, %r11
    jmp     .Lvec8

.Lvec4:
    test    %r12, %r12
    jz      .Lscalar

    vmovupd (%rax,%r11,8), %ymm2
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

.Lscalar:
    vxorpd  %xmm3, %xmm3, %xmm3     # scalar accumulator (tail, 0..3 elems)
    cmp     %r9, %r11
    jae     .Lcombine

.Lscalar_loop:
    vmovsd  (%rax,%r11,8), %xmm2
    vmulsd  (%rdx,%r11,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    inc     %r11
    cmp     %r9, %r11
    jb      .Lscalar_loop

.Lcombine:
    # y[i] = sum of all lanes of acc0/acc1 + scalar tail
    vaddpd          %ymm1, %ymm0, %ymm0
    vextractf128    $1, %ymm0, %xmm1    # xmm1 = [a2, a3]
    vaddpd          %xmm1, %xmm0, %xmm0 # xmm0 = [a0+a2, a1+a3]
    vhaddpd         %xmm0, %xmm0, %xmm0 # lane0 = total
    vaddsd          %xmm3, %xmm0, %xmm0
    vmovsd          %xmm0, (%rcx)

    add     $8, %rcx                # advance y
    inc     %r8
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
