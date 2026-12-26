# void trmv(long n, const double *L, const double *x, double *y)
#
# y[i] = sum_{j=0..i} L[i*n + j] * x[j]   (lower triangular, row-major)
#
# System V AMD64: n = rdi, L = rsi, x = rdx, y = rcx
#
# Per row i, compute the dot product of L's row segment (j = 0..i)
# with x[0..i], using AVX 256-bit vectors with scalar tail handling.
    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    push    %rbx

    xor     %r8d, %r8d                  # i = 0 (r8 = row index)
.Lrow_loop:
    # r10 = L + i*n*8   (row base pointer)
    mov     %r8, %rax
    imul    %rdi, %rax
    shl     $3, %rax
    lea     (%rsi,%rax,1), %r10
    # r11 = r10 + i*8 + 8   (one past last valid element of the row, j <= i)
    lea     8(%r10,%r8,8), %r11

    mov     %rdx, %rbx                  # rbx = running x pointer
    mov     %r10, %r9                   # r9  = running row pointer

    vxorps  %ymm0, %ymm0, %ymm0        # accumulators a..d
    vxorps  %ymm1, %ymm1, %ymm1
    vxorps  %ymm2, %ymm2, %ymm2
    vxorps  %ymm3, %ymm3, %ymm3

.L16:                                   # 16 doubles per iteration
    mov     %r11, %rax
    sub     %r9, %rax
    cmp     $128, %rax
    jl      .L8
    vmovupd (%r9), %ymm4
    vmulpd  %ymm4, (%rbx), %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%r9), %ymm4
    vmulpd  %ymm4, 32(%rbx), %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    vmovupd 64(%r9), %ymm4
    vmulpd  %ymm4, 64(%rbx), %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd 96(%r9), %ymm4
    vmulpd  %ymm4, 96(%rbx), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    add     $128, %r9
    add     $128, %rbx
    jmp     .L16

.L8:                                    # 8 doubles per iteration
    mov     %r11, %rax
    sub     %r9, %rax
    cmp     $64, %rax
    jl      .L4
    vmovupd (%r9), %ymm4
    vmulpd  %ymm4, (%rbx), %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%r9), %ymm4
    vmulpd  %ymm4, 32(%rbx), %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add     $64, %r9
    add     $64, %rbx

.L4:                                    # 4 doubles per iteration
    mov     %r11, %rax
    sub     %r9, %rax
    cmp     $32, %rax
    jl      .Ltail
    vmovupd (%r9), %ymm4
    vmulpd  %ymm4, (%rbx), %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %r9
    add     $32, %rbx

.Ltail:                                 # scalar remainder (cannot read
    cmp     %r11, %r9                   # past j = i: upper-triangle junk)
    jae     .Ldone
    vmovsd  (%r9), %xmm4
    vmulsd  %xmm4, (%rbx), %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    add     $8, %r9
    add     $8, %rbx
    jmp     .Ltail

.Ldone:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0        # full horizontal sum in lane 0
    vmovsd  %xmm0, (%rcx)              # y[i] = result

    add     $8, %rcx
    inc     %r8
    cmp     %rdi, %r8
    jb      .Lrow_loop

    pop     %rbx
    ret
    .size   trmv, .-trmv
