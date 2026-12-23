# atax: y = A^T * (A * x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Arguments (SysV AMD64):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp
#
# Algorithm:
#   for i in 0..m-1: tmp[i] = dot(A[i,:], x)
#   y[:] = 0
#   for i in 0..m-1: for j in 0..n-1: y[j] += tmp[i] * A[i,j]
#
# (y is zeroed first, then accumulated while computing tmp, in a single pass per row)

    .text
    .globl atax
    .type atax, @function
atax:
    movq    %rdi, %r10        # m
    movq    %rsi, %r11        # n
    # rdx = A, rcx = x, r8 = y, r9 = tmp  (kept as-is)

    movq    %r11, %rdi
    andq    $-4, %rdi          # rdi = n_vec = n rounded down to multiple of 4

    # ---------------- Zero y[0 .. n-1] ----------------
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rsi, %rsi
.Lzero_vec:
    cmpq    %rdi, %rsi
    jge     .Lzero_tail
    vmovupd %ymm0, (%r8,%rsi,8)
    addq    $4, %rsi
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %r11, %rsi
    jge     .Lzero_done
    movq    $0, (%r8,%rsi,8)
    incq    %rsi
    jmp     .Lzero_tail
.Lzero_done:

    xorq    %rax, %rax         # i = 0
.Louter:
    cmpq    %r10, %rax
    jge     .Lend

    # ---------------- dot product: sum = A[i,:] . x ----------------
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rsi, %rsi
.Ldot_vec:
    cmpq    %rdi, %rsi
    jge     .Ldot_hsum
    vmovupd (%rdx,%rsi,8), %ymm1
    vmovupd (%rcx,%rsi,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rsi
    jmp     .Ldot_vec
.Ldot_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ldot_tail:
    cmpq    %r11, %rsi
    jge     .Ldot_done
    vmovsd  (%rdx,%rsi,8), %xmm1
    vmovsd  (%rcx,%rsi,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rsi
    jmp     .Ldot_tail
.Ldot_done:
    vmovsd  %xmm0, (%r9,%rax,8)   # tmp[i] = sum

    # ---------------- update y: y[j] += sum * A[i,j] ----------------
    vbroadcastsd %xmm0, %ymm3
    xorq    %rsi, %rsi
.Lupd_vec:
    cmpq    %rdi, %rsi
    jge     .Lupd_tail
    vmovupd (%r8,%rsi,8), %ymm4
    vmovupd (%rdx,%rsi,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rsi,8)
    addq    $4, %rsi
    jmp     .Lupd_vec
.Lupd_tail:
    cmpq    %r11, %rsi
    jge     .Lupd_done
    vmovsd  (%r8,%rsi,8), %xmm4
    vmovsd  (%rdx,%rsi,8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rsi,8)
    incq    %rsi
    jmp     .Lupd_tail
.Lupd_done:

    leaq    (%rdx,%r11,8), %rdx   # advance row pointer by n doubles
    incq    %rax
    jmp     .Louter

.Lend:
    ret
    .size atax, .-atax
