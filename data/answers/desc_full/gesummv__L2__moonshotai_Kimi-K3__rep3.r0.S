# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# System V AMD64:
#   rdi = n        xmm0 = alpha    xmm1 = beta
#   rsi = A        rdx  = B        rcx  = tmp (unused, allowed)
#   r8  = x        r9   = y
#
# y[i] = alpha * dot(A[i,:], x) + beta * dot(B[i,:], x)
# A, B are row-major n*n doubles: element (i,j) at index i*n+j.

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    pushq   %rbx
    movq    %rdi, %r11
    shlq    $3, %r11              # r11 = 8*n          (row size in bytes)
    movq    %rdi, %rbx
    andq    $-8, %rbx
    shlq    $3, %rbx              # rbx = 8*(n & ~7)   (bytes covered by 8-wide blocks)
    xorq    %r10, %r10            # i = 0

    .p2align 4
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2   # acc A (elements 0-3 of block)
    vxorpd  %ymm3, %ymm3, %ymm3   # acc B (elements 0-3 of block)
    vxorpd  %ymm6, %ymm6, %ymm6   # acc A (elements 4-7 of block)
    vxorpd  %ymm7, %ymm7, %ymm7   # acc B (elements 4-7 of block)
    xorl    %ecx, %ecx            # j = byte offset within the row

    .p2align 4
.Lloop8:                          # process 8 columns per iteration
    cmpq    %rbx, %rcx
    jae     .Lloop8_done
    vmovupd (%r8,%rcx), %ymm4     # x[j..j+3]
    vmovupd 32(%r8,%rcx), %ymm5   # x[j+4..j+7]
    vmovupd (%rsi,%rcx), %ymm8
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmovupd 32(%rsi,%rcx), %ymm9
    vmulpd  %ymm5, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm6, %ymm6
    vmovupd (%rdx,%rcx), %ymm10
    vmulpd  %ymm4, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm3, %ymm3
    vmovupd 32(%rdx,%rcx), %ymm11
    vmulpd  %ymm5, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm7, %ymm7
    addq    $64, %rcx
    jmp     .Lloop8
.Lloop8_done:
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    # one more 4-wide block, if a full one remains
    leaq    32(%rcx), %rax
    cmpq    %r11, %rax
    ja      .Lskip4
    vmovupd (%r8,%rcx), %ymm4
    vmovupd (%rsi,%rcx), %ymm8
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmovupd (%rdx,%rcx), %ymm9
    vmulpd  %ymm4, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm3, %ymm3
    addq    $32, %rcx
.Lskip4:

    # horizontal sums -> xmm2 (A row dot x), xmm3 (B row dot x)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    # scalar tail (remaining n & 3 columns)
.Ltail:
    cmpq    %r11, %rcx
    jae     .Ltail_done
    vmovsd  (%rsi,%rcx), %xmm4
    vmulsd  (%r8,%rcx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%rdx,%rcx), %xmm5
    vmulsd  (%r8,%rcx), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    addq    $8, %rcx
    jmp     .Ltail
.Ltail_done:

    # y[i] = alpha*sumA + beta*sumB
    vmulsd  %xmm2, %xmm0, %xmm2
    vmulsd  %xmm3, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)

    addq    %r11, %rsi            # advance to next row of A
    addq    %r11, %rdx            # advance to next row of B
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
    popq    %rbx
    ret
    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
