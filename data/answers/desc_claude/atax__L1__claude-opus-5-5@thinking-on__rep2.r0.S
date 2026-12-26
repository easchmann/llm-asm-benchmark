# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V: rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Register use:
#   rax = n rounded down to a multiple of 4 (vector loop bound)
#   rdx = pointer to the current row of A
#   r10 = row index i
#   r11 = column index j

        .text
        .globl  atax
        .type   atax, @function
atax:
        movq    %rsi, %rax
        andq    $-4, %rax

# ---- y[0..n) = 0 ----
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %r11d, %r11d
        jmp     .Lz_cond
.Lz_loop:
        vmovupd %ymm0, (%r8,%r11,8)
        addq    $4, %r11
.Lz_cond:
        cmpq    %rax, %r11
        jl      .Lz_loop
.Lz_tail:
        cmpq    %rsi, %r11
        jge     .Lz_done
        movq    $0, (%r8,%r11,8)
        incq    %r11
        jmp     .Lz_tail
.Lz_done:

        xorl    %r10d, %r10d
.Lrow:
# ---- tmp[i] = dot(A[i,:], x) ----
        vxorpd  %ymm1, %ymm1, %ymm1
        xorl    %r11d, %r11d
        jmp     .Ld_cond
.Ld_loop:
        vmovupd (%rdx,%r11,8), %ymm2
        vmulpd  (%rcx,%r11,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $4, %r11
.Ld_cond:
        cmpq    %rax, %r11
        jl      .Ld_loop

        # Horizontal sum of the 4 lanes into xmm1[0]
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1

.Ld_tail:
        cmpq    %rsi, %r11
        jge     .Ld_done
        vmovsd  (%rdx,%r11,8), %xmm2
        vmulsd  (%rcx,%r11,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        incq    %r11
        jmp     .Ld_tail
.Ld_done:
        vmovsd  %xmm1, (%r9,%r10,8)

# ---- y[j] += A[i][j] * tmp[i] ----
        vbroadcastsd %xmm1, %ymm1
        xorl    %r11d, %r11d
        jmp     .Ly_cond
.Ly_loop:
        vmovupd (%rdx,%r11,8), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%r8,%r11,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r8,%r11,8)
        addq    $4, %r11
.Ly_cond:
        cmpq    %rax, %r11
        jl      .Ly_loop
.Ly_tail:
        cmpq    %rsi, %r11
        jge     .Ly_done
        vmovsd  (%rdx,%r11,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%r8,%r11,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%r11,8)
        incq    %r11
        jmp     .Ly_tail
.Ly_done:

        # Advance to the next row
        leaq    (%rdx,%rsi,8), %rdx
        incq    %r10
        cmpq    %rdi, %r10
        jl      .Lrow

        vzeroupper
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
