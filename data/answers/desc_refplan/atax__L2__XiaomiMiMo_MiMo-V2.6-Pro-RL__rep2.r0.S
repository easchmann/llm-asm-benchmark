        .text
        .globl  atax
        .type   atax, @function
atax:
        # System V AMD64: rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
        # Registers used: all caller-saved, no stack usage, no calls.
        movq    %rsi, %r11
        andq    $-4, %r11               # r11 = n & ~3  (length of vector replay part)

        vpxor   %ymm0, %ymm0, %ymm0     # zero

        # ---------------- clear y (its initial contents are undefined) ----------
        xorq    %r10, %r10
.Lclear_vec:
        cmpq    %r11, %r10
        jge     .Lclear_scalar
        vmovupd %ymm0, (%r8,%r10,8)     # y[j..j+3] = 0
        addq    $4, %r10
        jmp     .Lclear_vec

.Lclear_scalar:
        cmpq    %rsi, %r10
        jge     .Lrow
        vmovsd  %xmm0, (%r8,%r10,8)     # y[j] = 0
        incq    %r10
        jmp     .Lclear_scalar

        .p2align 4
        # ---------------- per row loop: tmp[i] = A[i] . x ; y += tmp[i] * A[i] --
.Lrow:
        testq   %rdi, %rdi
        jle     .Ldone

        # s = dot(A[i], x)
        vpxor   %ymm0, %ymm0, %ymm0     # 4-lane accumulator
        xorq    %r10, %r10
.Ldot_vec:
        cmpq    %r11, %r10
        jge     .Ldot_hsum
        vmovupd (%rdx,%r10,8), %ymm1
        vmovupd (%rcx,%r10,8), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %r10
        jmp     .Ldot_vec

.Ldot_hsum:                             # reduce the 4 lanes into xmm0[0]
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar:                           # tail columns j = (n & ~3) .. n-1
        cmpq    %rsi, %r10
        jge     .Lstore_s
        vmovsd  (%rdx,%r10,8), %xmm1
        vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %r10
        jmp     .Ldot_scalar

.Lstore_s:
        vmovsd  %xmm0, (%r9)            # tmp[i] = s
        vbroadcastsd (%r9), %ymm3       # s in all 4 lanes

        # y += s * A[i]
        xorq    %r10, %r10
.Lacc_vec:
        cmpq    %r11, %r10
        jge     .Lacc_scalar
        vmovupd (%rdx,%r10,8), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vmovupd (%r8,%r10,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r8,%r10,8)
        addq    $4, %r10
        jmp     .Lacc_vec

.Lacc_scalar:                           # tail columns
        cmpq    %rsi, %r10
        jge     .Lrow_next
        vmovsd  (%rdx,%r10,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r8,%r10,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8,%r10,8)
        incq    %r10
        jmp     .Lacc_scalar

.Lrow_next:
        leaq    (%rdx,%rsi,8), %rdx     # next row of A (advance by n doubles)
        addq    $8, %r9                 # next tmp[i]
        decq    %rdi
        jg      .Lrow

.Ldone:
        vzeroupper
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
