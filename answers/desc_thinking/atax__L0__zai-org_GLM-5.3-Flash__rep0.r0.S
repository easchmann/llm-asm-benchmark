# atax: y = A^T * (A * x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V AMD64 arguments:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# A is m x n row-major, so A(i,j) = A[i*n + j].
# Uses AVX/AVX2 (no AVX-512, no function calls).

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

    mov %rdi, %r12          # r12 = m (row counter)
    mov %rsi, %r14          # r14 = n
    mov %rdx, %r13          # r13 = A (current row pointer)
    mov %rcx, %rbx          # rbx = x
    mov %r9, %r15           # r15 = tmp (walking pointer)
                            # r8 = y (base, fixed)

    mov %r14, %rbp
    and $-4, %rbp           # rbp = n & ~3  (vector count, multiple of 4)

    # ------------------------------------------------------------------
    # Zero y[0 .. n-1]
    # ------------------------------------------------------------------
    vpxor %ymm0, %ymm0, %ymm0
    mov %r8, %r11
    mov %rbp, %rcx
    test %rcx, %rcx
    jz .Lztail
.Lzvec:
    vmovupd %ymm0, (%r11)
    add $32, %r11
    sub $4, %rcx
    jnz .Lzvec
.Lztail:
    mov %rbp, %r10
.Lztloop:
    cmp %r14, %r10
    jae .Lzdone
    movq %xmm0, (%r11)
    inc %r10
    add $8, %r11
    jmp .Lztloop
.Lzdone:

    # ------------------------------------------------------------------
    # for i = 0 .. m-1
    # ------------------------------------------------------------------
.Liloop:
    # --------------------------------------------------------------
    # tmp[i] = sum_j A[i*n+j] * x[j]
    # --------------------------------------------------------------
    vpxor %ymm0, %ymm0, %ymm0
    vpxor %ymm1, %ymm1, %ymm1
    vpxor %ymm2, %ymm2, %ymm2
    vpxor %ymm3, %ymm3, %ymm3
    mov %r13, %rax          # rax = runs over A row
    mov %rbx, %r11          # r11 = runs over x
    mov %rbp, %rcx
    test %rcx, %rcx
    jz .Ldtail
.Ldvec:
    vmovupd (%rax), %ymm4
    vmulpd (%r11), %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    vmovupd 32(%rax), %ymm5
    vmulpd 32(%r11), %ymm5, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1
    vmovupd 64(%rax), %ymm6
    vmulpd 64(%r11), %ymm6, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2
    vmovupd 96(%rax), %ymm7
    vmulpd 96(%r11), %ymm7, %ymm7
    vaddpd %ymm7, %ymm3, %ymm3
    add $128, %rax
    add $128, %r11
    sub $4, %rcx
    jnz .Ldvec
.Ldtail:
    mov %rbp, %r10
.Ldtloop:
    cmp %r14, %r10
    jae .Ldreduce
    vmovsd (%rax), %xmm4
    vmulsd (%r11), %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    inc %r10
    add $8, %rax
    add $8, %r11
    jmp .Ldtloop
.Ldreduce:
    # horizontal reduction of ymm0..ymm3 -> xmm0 (low 64 bits)
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0     # low 64 bits = total sum
    vmovsd %xmm0, (%r15)            # tmp[i] = dot product
    add $8, %r15
    vbroadcastsd %xmm0, %ymm6       # ymm6 = tmp[i] in all lanes

    # --------------------------------------------------------------
    # y[j] += A[i*n+j] * tmp[i]
    # --------------------------------------------------------------
    mov %r13, %rax          # rax = runs over A row
    mov %r8, %r11           # r11 = runs over y
    mov %rbp, %rcx
    test %rcx, %rcx
    jz .Lytail
.Lyvec:
    vmovupd (%rax), %ymm4
    vmulpd %ymm6, %ymm4, %ymm4      # A row * tmp[i]
    vmovupd (%r11), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5      # y[j..j+3] += ...
    vmovupd %ymm5, (%r11)
    add $32, %rax
    add $32, %r11
    sub $4, %rcx
    jnz .Lyvec
.Lytail:
    mov %rbp, %r10
.Lytloop:
    cmp %r14, %r10
    jae .Lynext
    vmovsd (%rax), %xmm4
    vmulsd %xmm6, %xmm4, %xmm4      # A * tmp[i]
    vaddsd (%r11), %xmm4, %xmm4     # + y[j]
    vmovsd %xmm4, (%r11)
    inc %r10
    add $8, %rax
    add $8, %r11
    jmp .Lytloop
.Lynext:
    lea (%r13,%r14,8), %r13         # advance A to next row (+ n*8 bytes)
    dec %r12
    jnz .Liloop

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size atax, .-atax
