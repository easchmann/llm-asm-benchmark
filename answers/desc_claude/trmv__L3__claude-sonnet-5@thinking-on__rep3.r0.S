# trmv: y = L * x, where L is lower triangular (row-major, n x n)
# void trmv(long n, const double *L, const double *x, double *y)
#   rdi = n, rsi = L, rdx = x, rcx = y

    .text
    .globl trmv
    .type trmv,@function
trmv:
    xor     %r8, %r8            # i = 0
    mov     %rsi, %r9           # row_ptr = L + i*n  (starts at L)

.L_outer:
    cmp     %rdi, %r8
    jge     .L_done

    lea     1(%r8), %r10        # len = i + 1
    mov     %r10, %r11
    and     $-4, %r11           # vec_limit = len & ~3
    xor     %eax, %eax          # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0

.L_vec:
    cmp     %r11, %rax
    jge     .L_vec_done
    vmovupd (%r9,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    add     $4, %rax
    jmp     .L_vec

.L_vec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0  # xmm0[0] = sum of 4 lanes

.L_scalar:
    cmp     %r10, %rax
    jge     .L_scalar_done
    vmovsd  (%r9,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .L_scalar

.L_scalar_done:
    vmovsd  %xmm0, (%rcx,%r8,8)

    lea     (%r9,%rdi,8), %r9   # row_ptr += n elements (next row)
    inc     %r8
    jmp     .L_outer

.L_done:
    vzeroupper
    ret
    .size trmv, .-trmv
