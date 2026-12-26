# call-id: 591180
#
# atax.S - x86-64 (System V ABI, GNU as, AT&T syntax) implementation of
#
#   void atax(long m, long n, const double *A, const double *x,
#             double *y, double *tmp)
#
# Computes (y is zero-initialized first):
#   tmp[i] = sum_j A[i][j] * x[j]          (i = 0 .. m-1)
#   y[j]  += A[i][j] * tmp[i]              (row by row)
#
# A is m x n row-major.  Uses only AVX (256/128-bit VEX) plus base SSE2
# semantics; no AVX-512, no FMA, no external calls.

        .text
        .p2align 4
        .globl  atax
        .type   atax, @function

atax:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Save arguments into callee-saved registers.
        movq    %rdi, %rbx              # rbx = m  (rows remaining)
        movq    %rsi, %rbp              # rbp = n
        movq    %rdx, %r12              # r12 = A  (base of current row)
        movq    %rcx, %r13              # r13 = x
        movq    %r8,  %r14              # r14 = y
        movq    %r9,  %r15              # r15 = tmp (advances 1 double per row)

        # --------------------- y[0 .. n-1] = 0 ---------------------
        vxorps  %ymm0, %ymm0, %ymm0     # zero block (low xmm is zero too)
        movq    %rbp, %rax
        shlq    $3, %rax                # rax = total bytes = 8n
        movq    %rax, %rcx
        andq    $-32, %rcx              # rcx = end of full 32-byte blocks
        xorl    %edx, %edx              # rdx = byte offset
.Lzero32:
        cmpq    %rcx, %rdx
        jae     .LzeroTail
        vmovupd %ymm0, (%r14,%rdx)
        addq    $32, %rdx
        jmp     .Lzero32
.LzeroTail:                             # leftover: 0, 8, 16 or 24 bytes
        movq    %rax, %r10
        subq    %rcx, %r10
        cmpq    $16, %r10
        jb      .Lzero8
        vmovupd %xmm0, (%r14,%rcx)      # 16-byte tail
        addq    $16, %rcx
.Lzero8:
        cmpq    %rax, %rcx
        jae     .LzeroDone
        vmovsd  %xmm0, (%r14,%rcx)      # 8-byte tail
.LzeroDone:

        # ===================== loop over rows =====================
.Lrow:
        # -------- tmp[i] = sum_j A[i][j] * x[j] (dot product) --------
        vxorps  %ymm0, %ymm0, %ymm0     # accumulator (even 32B blocks)
        vxorps  %ymm4, %ymm4, %ymm4     # accumulator (odd 32B blocks)
        movq    %rbp, %rcx
        shlq    $3, %rcx                # rcx = 8n bytes
        movq    %rcx, %r11
        andq    $-32, %r11              # r11 = end of full 32B blocks
        movq    %r11, %r10
        andq    $-64, %r10              # r10 = end of full 64B pairs
        xorl    %edx, %edx              # rdx = byte offset
.Ldot64:
        cmpq    %r10, %rdx
        jae     .Ldot32
        vmovupd (%r12,%rdx), %ymm1
        vmulpd  (%r13,%rdx), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 32(%r12,%rdx), %ymm2
        vmulpd  32(%r13,%rdx), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        addq    $64, %rdx
        jmp     .Ldot64
.Ldot32:
        cmpq    %r11, %rdx
        jae     .LdotTail
        vmovupd (%r12,%rdx), %ymm1
        vmulpd  (%r13,%rdx), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %rdx
        jmp     .Ldot32
.LdotTail:                              # 0..3 remaining elements
        vxorps  %xmm3, %xmm3, %xmm3
.LdotTailLp:
        cmpq    %rcx, %rdx
        jae     .LdotHsum
        vmovsd  (%r12,%rdx), %xmm1
        vmulsd  (%r13,%rdx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3
        addq    $8, %rdx
        jmp     .LdotTailLp
.LdotHsum:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vextractf128 $1, %ymm4, %xmm1
        vaddpd  %xmm1, %xmm4, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     # full vector sum in xmm0
        vaddsd  %xmm3, %xmm0, %xmm0     # add scalar tail
        vmovsd  %xmm0, (%r15)           # tmp[i] = dot product

        # --------- y[j] += A[i][j] * tmp[i] (scaled row update) ---------
        vunpcklpd %xmm0, %xmm0, %xmm2   # xmm2 = {t, t}
        vinsertf128 $0, %xmm2, %ymm2, %ymm2   # ymm2 low = {t, t}
        vinsertf128 $1, %xmm2, %ymm2, %ymm2   # ymm2 = {t, t, t, t}
        movq    %rbp, %rcx
        shlq    $3, %rcx                # rcx = 8n bytes
        movq    %rcx, %r11
        andq    $-32, %r11              # r11 = end of full 32B blocks
        xorl    %edx, %edx              # rdx = byte offset
.Laxpy32:
        cmpq    %r11, %rdx
        jae     .LaxpyTail
        vmovupd (%r12,%rdx), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vmovupd (%r14,%rdx), %ymm3
        vaddpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm3, (%r14,%rdx)
        addq    $32, %rdx
        jmp     .Laxpy32
.LaxpyTail:                             # 0..3 remaining elements
        cmpq    %rcx, %rdx
        jae     .LaxpyDone
        vmovsd  (%r12,%rdx), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%r14,%rdx), %xmm3
        vaddsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%r14,%rdx)
        addq    $8, %rdx
        jmp     .LaxpyTail
.LaxpyDone:
        movq    %rbp, %rcx
        shlq    $3, %rcx
        addq    %rcx, %r12              # advance A to next row
        addq    $8, %r15                # advance tmp pointer
        decq    %rbx
        jg      .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
