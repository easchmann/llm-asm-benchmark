# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# System V AMD64 calling convention:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Uses AVX (4 doubles per vector) with scalar tails.

    .text
    .globl  atax
    .type   atax, @function
atax:
    push    %rbx
    push    %r12

    mov     %rsi, %rbx
    and     $-4, %rbx               # n4  = n rounded down to multiple of 4
    mov     %rsi, %r12
    and     $-16, %r12              # n16 = n rounded down to multiple of 16

    # -------- for (j = 0; j < n; j++) y[j] = 0.0; --------
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax              # j = 0
.Lzero_vec:
    cmp     %rbx, %rax
    jge     .Lzero_scalar
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lzero_vec
.Lzero_scalar:
    cmp     %rsi, %rax
    jge     .Louter_setup
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .Lzero_scalar

.Louter_setup:
    xor     %r10d, %r10d            # i = 0
    mov     %rdx, %r11              # r11 = &A[i*n] (current row)

.Louter:
    cmp     %rdi, %r10
    jge     .Lret

    # -------- tmp[i] = sum_j A[i*n+j] * x[j] --------
    vxorpd  %ymm0, %ymm0, %ymm0     # four independent partial sums
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xor     %eax, %eax              # j = 0

.Ldot16:                            # 16 doubles per iteration
    cmp     %r12, %rax
    jge     .Ldot16_done
    vmovupd   (%r11,%rax,8), %ymm4
    vmovupd 32(%r11,%rax,8), %ymm5
    vmovupd 64(%r11,%rax,8), %ymm6
    vmovupd 96(%r11,%rax,8), %ymm7
    vmulpd    (%rcx,%rax,8), %ymm4, %ymm4
    vmulpd  32(%rcx,%rax,8), %ymm5, %ymm5
    vmulpd  64(%rcx,%rax,8), %ymm6, %ymm6
    vmulpd  96(%rcx,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    add     $16, %rax
    jmp     .Ldot16
.Ldot16_done:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

.Ldot4:                             # 4 doubles per iteration
    cmp     %rbx, %rax
    jge     .Ldot4_done
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $4, %rax
    jmp     .Ldot4
.Ldot4_done:
    # horizontal reduction of ymm0 -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ldot_scalar:                       # remaining 0..3 elements
    cmp     %rsi, %rax
    jge     .Ldot_done
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .Ldot_scalar
.Ldot_done:
    vmovsd  %xmm0, (%r9,%r10,8)     # tmp[i] = dot product
    vbroadcastsd %xmm0, %ymm1       # ymm1 = tmp[i] in all four lanes

    # -------- for (j = 0; j < n; j++) y[j] += A[i*n+j] * tmp[i]; --------
    xor     %eax, %eax              # j = 0
.Ly_vec:
    cmp     %rbx, %rax
    jge     .Ly_scalar
    vmovupd (%r8,%rax,8), %ymm2
    vmulpd  (%r11,%rax,8), %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Ly_vec
.Ly_scalar:
    cmp     %rsi, %rax
    jge     .Lnext_i
    vmovsd  (%r8,%rax,8), %xmm2
    vmulsd  (%r11,%rax,8), %xmm0, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    inc     %rax
    jmp     .Ly_scalar

.Lnext_i:
    lea     (%r11,%rsi,8), %r11     # advance to next row: += n doubles
    inc     %r10
    jmp     .Louter

.Lret:
    vzeroupper
    pop     %r12
    pop     %rbx
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
