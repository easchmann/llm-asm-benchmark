# atax: y = A^T * (A * x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V AMD64 arguments:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# A is m x n row-major: A(i,j) = A[i*n + j].
# Uses AVX/AVX2 only (no AVX-512, no function calls).

    .text
    .globl atax
    .type atax, @function

atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12          # r12 = m
    mov %rsi, %r14          # r14 = n
    mov %rdx, %r13          # r13 = A (current row base)
    mov %rcx, %rbx          # rbx = x
    mov %r9, %r15           # r15 = tmp (walking pointer)
    mov %r8, %rbp           # rbp = y (base)

    mov %r14, %r10
    and $-4, %r10           # r10 = n & ~3 (number of vector elements)

    # ------------------------------------------------------------------
    # Zero y[0 .. n-1]
    # ------------------------------------------------------------------
    vpxor %ymm0, %ymm0, %ymm0
    mov %rbp, %r11          # r11 = &y[j]
    xor %ecx, %ecx          # j = 0
.Lzvec:
    cmp %r10, %rcx
    jae .Lztail
    vmovupd %ymm0, (%r11,%rcx,8)
    add $4, %rcx
    jmp .Lzvec
.Lztail:
    cmp %r14, %rcx
    jae .Lzdone
    vmovsd %xmm0, (%r11,%rcx,8)
    inc %rcx
    jmp .Lztail
.Lzdone:

    # ------------------------------------------------------------------
    # for i = 0 .. m-1
    # ------------------------------------------------------------------
.Liloop:
    # --------------------------------------------------------------
    # tmp[i] = sum_j A[i*n+j] * x[j]
    # --------------------------------------------------------------
    # ymm0 = 4 vector partial sums; xmm5 = scalar tail accumulator.
    # NOTE: the tail must NOT accumulate into xmm0, because any
    # VEX.128 scalar instruction zeroes bits 255:128 of its YMM
    # destination, destroying the partial sums in the upper lanes.
    vpxor %ymm0, %ymm0, %ymm0
    vpxor %xmm5, %xmm5, %xmm5
    mov %r13, %rax          # rax = A row
    mov %rbx, %r11          # r11 = x
    xor %ecx, %ecx          # j = 0
.Ldvec:
    cmp %r10, %rcx
    jae .Ldtail
    vmovupd (%rax,%rcx,8), %ymm2
    vmulpd (%r11,%rcx,8), %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $4, %rcx
    jmp .Ldvec
.Ldtail:
    cmp %r14, %rcx
    jae .Ldreduce
    vmovsd (%rax,%rcx,8), %xmm2
    vmulsd (%r11,%rcx,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5      # scalar tail sum in xmm5 only
    inc %rcx
    jmp .Ldtail
.Ldreduce:
    # horizontal reduction: ymm0 = [p0,p1,p2,p3] -> low 64 bits of xmm0 = total
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [p2,p3]
    vaddpd %xmm1, %xmm0, %xmm0      # [p0+p2, p1+p3]
    vhaddpd %xmm0, %xmm0, %xmm0     # low 64 bits = p0+p1+p2+p3
    vaddsd %xmm5, %xmm0, %xmm0      # add scalar tail terms
    vmovsd %xmm0, (%r15)            # tmp[i] = dot product
    add $8, %r15
    vbroadcastsd %xmm0, %ymm6       # ymm6 = tmp[i] in all lanes

    # --------------------------------------------------------------
    # y[j] += A[i*n+j] * tmp[i]
    # --------------------------------------------------------------
    mov %r13, %rax          # rax = A row
    mov %rbp, %r11          # r11 = y
    xor %ecx, %ecx          # j = 0
.Lyvec:
    cmp %r10, %rcx
    jae .Lytail
    vmovupd (%rax,%rcx,8), %ymm2
    vmulpd %ymm6, %ymm2, %ymm2      # A row * tmp[i]
    vmovupd (%r11,%rcx,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rcx,8)
    add $4, %rcx
    jmp .Lyvec
.Lytail:
    cmp %r14, %rcx
    jae .Lynext
    vmovsd (%rax,%rcx,8), %xmm2
    vmulsd %xmm6, %xmm2, %xmm2      # A * tmp[i]
    vaddsd (%r11,%rcx,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%rcx,8)
    inc %rcx
    jmp .Lytail
.Lynext:
    lea (%r13,%r14,8), %r13         # advance A to next row (+ n*8 bytes)
    dec %r12
    jnz .Liloop

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size atax, .-atax
