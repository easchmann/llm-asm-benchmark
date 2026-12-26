/* gemver — x86-64, AT&T syntax, System V, leaf function.
 *
 * Register plan:
 *   r12 = n (callee saved, restored), r13 = A base (callee saved, restored)
 *   xmm0 = alpha, xmm1 = beta (kept for the whole body)
 *   ymm14 = splat of beta (used by the vector pass of phase 2)
 *
 * Stack arguments after the two pushes in the prologue
 *   (rsp = entry_rsp - 16):
 *   w = 24(%rsp), x = 32(%rsp), y = 40(%rsp), z = 48(%rsp)
 *
 * Phases 1..3 are processed exactly as in the C code with AVX
 * 4-wide vector loops plus at most 3 scalar tail elements.
 * Phase 4 accumulates w[i] strictly left-to-right (the same order as the
 * C code), so every produced double is bit identical to the reference.
 */

        .text
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %r12
        pushq   %r13

        movq    %rdi, %r12                      /* r12 = n            */
        movq    %rsi, %r13                      /* r13 = A            */
        vbroadcastsd %xmm1, %ymm14              /* ymm14 = [beta]*4   */

        /* ==================================================================
           Phase 1 :  A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]

           rdi  = i countdown          rsi  = &A[i*n]
           rdx  = &u1[i]               r8   = &u2[i]
           rcx  = v1 base              r9   = v2 base
           r10  = j index              r11/rax = chunk / tail counts
           ================================================================== */
        movq    %r12, %rdi
        movq    %r13, %rsi
.L1row:
        movq    %r12, %r11
        movq    %r12, %rax
        shrq    $2, %r11                        # 4-wide chunk count
        andq    $3, %rax                        # scalar tail count
        xorl    %r10d, %r10d                    # j = 0
        vbroadcastsd (%rdx), %ymm2              # ymm2 = u1[i]
        vbroadcastsd (%r8),  %ymm7              # ymm7 = u2[i]
        testq   %r11, %r11
        je      .L1tail
.L1vec:
        vmovupd (%rsi,%r10,8), %ymm3            # A[i][j..]
        vmovupd (%rcx,%r10,8), %ymm4            # v1[j..]
        vmulpd  %ymm4, %ymm2, %ymm5             # u1[i]*v1[j..]
        vaddpd  %ymm5, %ymm3, %ymm3             # A + u1*v1
        vmovupd (%r9,%r10,8), %ymm6             # v2[j..]
        vmulpd  %ymm6, %ymm7, %ymm6             # u2[i]*v2[j..]
        vaddpd  %ymm6, %ymm3, %ymm3             # + u2*v2
        vmovupd %ymm3, (%rsi,%r10,8)
        addq    $4, %r10
        decq    %r11
        jnz     .L1vec
.L1tail:
        testq   %rax, %rax
        je      .L1next
.L1scal:
        vmovsd  (%rsi,%r10,8), %xmm3
        vmovsd  (%rcx,%r10,8), %xmm4
        vmulsd  %xmm4, %xmm2, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        vmovsd  (%r9,%r10,8), %xmm4
        vmulsd  %xmm4, %xmm7, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%rsi,%r10,8)
        addq    $1, %r10
        decq    %rax
        jnz     .L1scal
.L1next:
        leaq    (%rsi,%r12,8), %rsi             # next row (+ n*8 bytes)
        addq    $8, %rdx                        # &u1[i+1]
        addq    $8, %r8                         # &u2[i+1]
        decq    %rdi
        jnz     .L1row

        /* ==================================================================
           Phase 2 :  x[i] += beta * A[j*n+i] * y[j]
           Interchanged : j is outer (rows of A are walked contiguously),
           the contributions for every fixed i are still added in j order.

           rdi = j countdown, rsi = &A[j*n], rcx = &y[j]
           rdx = x base, r10 = i index, r11/rax = counts
           ================================================================== */
        movq    %r12, %rdi
        movq    %r13, %rsi
        movq    32(%rsp), %rdx                  # x
        movq    40(%rsp), %rcx                  # y
.L2row:
        movq    %r12, %r11
        movq    %r12, %rax
        shrq    $2, %r11
        andq    $3, %rax
        xorl    %r10d, %r10d
        vbroadcastsd (%rcx), %ymm2              # ymm2 = y[j]
        testq   %r11, %r11
        je      .L2tail
.L2vec:
        vmovupd (%rsi,%r10,8), %ymm3            # A[j][i..]
        vmulpd  %ymm14, %ymm3, %ymm3            # beta * A
        vmulpd  %ymm2, %ymm3, %ymm3             # * y[j]
        vmovupd (%rdx,%r10,8), %ymm4            # x[i..]
        vaddpd  %ymm3, %ymm4, %ymm4             # x + term
        vmovupd %ymm4, (%rdx,%r10,8)
        addq    $4, %r10
        decq    %r11
        jnz     .L2vec
.L2tail:
        testq   %rax, %rax
        je      .L2next
.L2scal:
        vmovsd  (%rsi,%r10,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3             # beta * A
        vmulsd  (%rcx), %xmm3, %xmm3            # * y[j]
        vmovsd  (%rdx,%r10,8), %xmm4
        vaddsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%rdx,%r10,8)
        addq    $1, %r10
        decq    %rax
        jnz     .L2scal
.L2next:
        leaq    (%rsi,%r12,8), %rsi
        addq    $8, %rcx
        decq    %rdi
        jnz     .L2row

        /* ==================================================================
           Phase 3 :  x[i] += z[i]
           ================================================================== */
        movq    32(%rsp), %rdx                  # x
        movq    48(%rsp), %rcx                  # z
        movq    %r12, %r11
        movq    %r12, %rax
        shrq    $2, %r11
        andq    $3, %rax
        xorl    %r10d, %r10d
        testq   %r11, %r11
        je      .L3tail
.L3vec:
        vmovupd (%rdx,%r10,8), %ymm3
        vmovupd (%rcx,%r10,8), %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%rdx,%r10,8)
        addq    $4, %r10
        decq    %r11
        jnz     .L3vec
.L3tail:
        testq   %rax, %rax
        je      .L3done
.L3scal:
        vmovsd  (%rdx,%r10,8), %xmm3
        vmovsd  (%rcx,%r10,8), %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdx,%r10,8)
        addq    $1, %r10
        decq    %rax
        jnz     .L3scal
.L3done:

        /* ==================================================================
           Phase 4 :  w[i] += alpha * A[i*n+j] * x[j]

           The accumulator keeps the exact left-to-right addition order of
           the C code (w[i], then j = 0, 1, ..., n-1), so the results are
           bit identical to the reference implementation.  Every access is
           in bounds and only 8 bytes wide.

           rdi = i countdown, rsi = &A[i*n], rdx = x base, r8 = &w[i]
           ================================================================== */
        movq    %r12, %rdi
        movq    %r13, %rsi
        movq    32(%rsp), %rdx                  # x
        movq    24(%rsp), %r8                   # w
.L4row:
        vmovsd  (%r8), %xmm6                    # acc = w[i]
        xorl    %r10d, %r10d                    # j = 0
        movq    %r12, %r11                      # j count = n
.L4col:
        vmovsd  (%rsi,%r10,8), %xmm3            # A[i][j]
        vmulsd  %xmm0, %xmm3, %xmm3             # alpha * A[i][j]
        vmulsd  (%rdx,%r10,8), %xmm3, %xmm3     # * x[j]
        vaddsd  %xmm3, %xmm6, %xmm6             # acc = acc + term
        addq    $1, %r10
        decq    %r11
        jnz     .L4col
        vmovsd  %xmm6, (%r8)                    # w[i] = acc
        leaq    (%rsi,%r12,8), %rsi             # next row
        addq    $8, %r8                         # &w[i+1]
        decq    %rdi
        jnz     .L4row

        popq    %r13
        popq    %r12
        ret
        .size   gemver, .-gemver

        .section        .note.GNU-stack,"",@progbits
