# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64: m=%rdi, n=%rsi, A=%rdx, x=%rcx, y=%r8, tmp=%r9
#
# for (j = 0; j < n; j++) y[j] = 0.0;
# for (i = 0; i < m; i++) {
#     tmp[i] = 0.0;
#     for (j = 0; j < n; j++) tmp[i] += A[i*n+j] * x[j];
#     for (j = 0; j < n; j++) y[j]    += A[i*n+j] * tmp[i];
# }

    .text
    .globl atax
    .type  atax, @function
atax:
    push %rbx
    push %r12

    # rbx = n & ~3 : element count of the 4-wide vectorized part
    mov  %rsi, %rbx
    and  $-4, %rbx

    # r10 = n * 8 : row stride of A in bytes
    mov  %rsi, %r10
    shl  $3, %r10

    vpxor %xmm0, %xmm0, %xmm0

    # ----------------- zero y[0..n-1] -----------------
    xor  %rax, %rax
.Lzero_vec:
    cmp  %rbx, %rax
    jae  .Lzero_tail
    vmovupd %ymm0, (%r8,%rax,8)
    add  $4, %rax
    jmp  .Lzero_vec
.Lzero_tail:
    cmp  %rsi, %rax
    jae  .Lzero_done
    vmovsd %xmm0, (%r8,%rax,8)
    inc  %rax
    jmp  .Lzero_tail
.Lzero_done:

    # ----------------- main loop over rows -----------------
    # rdx walks A row by row (starts at A, advanced by stride each i)
    xor  %r12, %r12                 # i = 0
.Li_loop:
    # ---- pass 1: tmp[i] = sum_j A_row[j] * x[j] ----
    vxorpd %xmm1, %xmm1, %xmm1      # accumulator (upper ymm lanes zeroed too)
    xor  %rax, %rax
.Ldot_vec:
    cmp  %rbx, %rax
    jae  .Ldot_tail
    vmovupd (%rdx,%rax,8), %ymm2    # A_row[j..j+3]
    vmovupd (%rcx,%rax,8), %ymm3    # x[j..j+3]
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add  $4, %rax
    jmp  .Ldot_vec
.Ldot_tail:
    cmp  %rsi, %rax
    jae  .Ldot_done
    vmovsd (%rdx,%rax,8), %xmm2     # A_row[j]
    vmulsd (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    inc  %rax
    jmp  .Ldot_tail
.Ldot_done:
    vmovsd %xmm1, (%r9,%r12,8)      # tmp[i] = accumulator

    # broadcast tmp[i] into all lanes of ymm0 (AVX memory-broadcast form)
    vbroadcastsd (%r9,%r12,8), %ymm0

    # ---- pass 2: y[j] += A_row[j] * tmp[i] ----
    xor  %rax, %rax
.Ly_vec:
    cmp  %rbx, %rax
    jae  .Ly_tail
    vmovupd (%rdx,%rax,8), %ymm2    # A_row[j..j+3]
    vmulpd %ymm0, %ymm2, %ymm2      # * tmp[i]
    vaddpd (%r8,%rax,8), %ymm2, %ymm2   # + y[j..j+3]
    vmovupd %ymm2, (%r8,%rax,8)
    add  $4, %rax
    jmp  .Ly_vec
.Ly_tail:
    cmp  %rsi, %rax
    jae  .Li_next
    vmovsd (%rdx,%rax,8), %xmm2     # A_row[j]
    vmulsd %xmm1, %xmm2, %xmm2      # * tmp[i]
    vaddsd (%r8,%rax,8), %xmm2, %xmm2   # + y[j]
    vmovsd %xmm2, (%r8,%rax,8)
    inc  %rax
    jmp  .Ly_tail
.Li_next:
    add  %r10, %rdx                 # advance to next row of A
    inc  %r12
    cmp  %rdi, %r12
    jb   .Li_loop

    pop  %r12
    pop  %rbx
    ret

    .size atax, .-atax
