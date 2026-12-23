# gemm: C = beta*C + alpha*A*B, row-major, in-place update of C.
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# SysV: ni=rdi  nj=rsi  nk=rdx  alpha=xmm0  beta=xmm1  C=rcx  A=r8  B=r9

    .text
    .globl  gemm
    .p2align 4
gemm:
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdx, %rbp              # rbp = nk (constant: A row stride)

# ------------- loop over rows i of C -------------------------------
# rdi = rows remaining, rsi = nj, rbp = nk,
# rcx = current C row, r8 = current A row, r9 = B base
.Li_loop:
    # ---- scale row: C[i][j] *= beta --------------------------------
    vbroadcastsd %xmm1, %ymm3
    mov     %rcx, %r11
    mov     %rsi, %rax

.Lscale_vec8:
    cmp     $8, %rax
    jl      .Lscale_vec4
    vmovups (%r11), %ymm4
    vmovups 32(%r11), %ymm5
    vmulpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vmovups %ymm4, (%r11)
    vmovups %ymm5, 32(%r11)
    add     $64, %r11
    sub     $8, %rax
    jnz     .Lscale_vec8

.Lscale_vec4:
    cmp     $4, %rax
    jl      .Lscale_tail
    vmovups (%r11), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovups %ymm4, (%r11)
    add     $32, %r11
    sub     $4, %rax
    jnz     .Lscale_vec4

.Lscale_tail:
    test    %rax, %rax
    jz      .Lscale_done
    vmulsd  (%r11), %xmm1, %xmm4
    vmovsd  %xmm4, (%r11)
    add     $8, %r11
    dec     %rax
    jnz     .Lscale_tail
.Lscale_done:

    # ---- k loop: C[i][:] += alpha*A[i][k] * B[k][:] ------------------
    mov     %rcx, %r14              # r14 = current C row pointer
    mov     %r9,  %r10              # r10 = current B row pointer (row k)
    mov     %r8,  %r12              # r12 = &A[i][k]
    mov     %rdx, %r15              # r15 = k counter (rdx == nk here)

.Lk_loop:
    vmulsd  (%r12), %xmm0, %xmm2    # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2       # ymm2 = broadcast t

    mov     %r14, %r11              # r11 = C row pointer
    mov     %r10, %r13              # r13 = B row pointer
    mov     %rsi, %rax              # rax = nj element count

.Laxpy_vec8:
    cmp     $8, %rax
    jl      .Laxpy_vec4
    vmovups (%r13), %ymm4
    vmovups 32(%r13), %ymm5
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm2, %ymm5, %ymm5
    vaddpd  (%r11), %ymm4, %ymm4
    vaddpd  32(%r11), %ymm5, %ymm5
    vmovups %ymm4, (%r11)
    vmovups %ymm5, 32(%r11)
    add     $64, %r11
    add     $64, %r13
    sub     $8, %rax
    jnz     .Laxpy_vec8

.Laxpy_vec4:
    cmp     $4, %rax
    jl      .Laxpy_tail
    vmovups (%r13), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r11), %ymm4, %ymm4
    vmovups %ymm4, (%r11)
    add     $32, %r11
    add     $32, %r13
    sub     $4, %rax
    jnz     .Laxpy_vec4

.Laxpy_tail:
    test    %rax, %rax
    jz      .Laxpy_done
    vmulsd  (%r13), %xmm2, %xmm4
    vaddsd  (%r11), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11)
    add     $8, %r11
    add     $8, %r13
    dec     %rax
    jnz     .Laxpy_tail
.Laxpy_done:

    lea     (%r10,%rsi,8), %r10     # next B row
    add     $8, %r12                # next A element
    dec     %r15
    jnz     .Lk_loop

    # advance to next row of C and A
    lea     (%rcx,%rsi,8), %rcx
    lea     (%r8,%rbp,8), %r8
    dec     %rdi
    jnz     .Li_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret
