/* call-id: 165572 */
/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * Computes y = A^T (A x) for an m-by-n row-major matrix A:
 *   phase 1: tmp[i] = sum_j A[i*n+j] * x[j]         (tmp = A*x)
 *   phase 2: y[0..n-1] = 0
 *   phase 3: y[j] += A[i*n+j] * tmp[i]              (y += A^T * tmp)
 *
 * System V AMD64 entry: rdi=m rsi=n rdx=A rcx=x r8=y r9=tmp
 * Uses only AVX (SSE2-owning), no AVX-512, no calls, leaf function.
 */

    .text
    .globl atax
    .type atax, @function
    .p2align 4
atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r15              # r15 = m
    mov %rdx, %r13              # r13 = A base
    mov %r8,  %rbp              # rbp = y base
    mov %rsi, %r14
    shl $3,  %r14               # r14 = n * 8 (row stride in bytes)

/* ---------------- phase 1: tmp = A * x ---------------- */
    mov %r9,  %r12              # r12 = tmp write pointer
    mov %r13, %rbx              # rbx = current A row pointer
    mov %r15, %rdi              # row counter
    .p2align 4
.Lp1_row:
    vxorps %ymm0, %ymm0, %ymm0  # acc0 = 0
    vxorps %ymm1, %ymm1, %ymm1  # acc1 = 0
    mov %rbx, %rax              # rax = A row pointer
    mov %rcx, %r11              # r11 = x + j
    lea (%rbx,%r14), %rdx       # rdx = one-past end of A row
.Lp1_8:
    lea 64(%rax), %r10
    cmp %rdx, %r10
    ja .Lp1_4                   # loop while 8 doubles remain
    vmovupd (%rax), %ymm2
    vmovupd (%r11), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vmovupd 32(%rax), %ymm2
    vmovupd 32(%r11), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    add $64, %rax
    add $64, %r11
    jmp .Lp1_8
.Lp1_4:
    lea 32(%rax), %r10
    cmp %rdx, %r10
    ja .Lp1_scal                # one more block of 4?
    vmovupd (%rax), %ymm2
    vmovupd (%r11), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $32, %rax
    add $32, %r11
.Lp1_scal:
    vxorps %xmm2, %xmm2, %xmm2  # scalar tail accumulator
.Lp1_sloop:
    cmp %rdx, %rax
    jae .Lp1_hsum
    vmovsd (%rax), %xmm4
    vmulsd (%r11), %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    add $8, %rax
    add $8, %r11
    jmp .Lp1_sloop
.Lp1_hsum:
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0 # full 4-lane sum in low 64 bits
    vaddsd  %xmm2, %xmm0, %xmm0 # add scalar tail
    vmovsd  %xmm0, (%r12)       # tmp[i] = result
    add $8, %r12
    add %r14, %rbx              # next row of A
    dec %rdi
    jnz .Lp1_row

/* ---------------- phase 2: zero y ---------------- */
    vxorps %ymm0, %ymm0, %ymm0
    mov %rbp, %rdx              # rdx = y write pointer
    mov %r14, %r11              # r11 = bytes to zero (= n*8)
.Lp2_32:
    cmp $32, %r11
    jb .Lp2_8
    vmovupd %ymm0, (%rdx)
    add $32, %rdx
    sub $32, %r11
    jmp .Lp2_32
.Lp2_8:
    test %r11, %r11
    jz .Lp2_done
    vmovsd %xmm0, (%rdx)
    add $8, %rdx
    sub $8, %r11
    jmp .Lp2_8
.Lp2_done:

/* ---------------- phase 3: y += A^T * tmp ---------------- */
    mov %r13, %rbx              # rbx = A base
    mov %r9,  %r12              # r12 = tmp read pointer
    mov %r15, %rdi              # row counter
    .p2align 4
.Lp3_row:
    vbroadcastsd (%r12), %ymm4  # ymm4 = tmp[i] broadcast
    mov %rbx, %rax              # rax = A row pointer
    lea (%rbx,%r14), %r11       # r11 = one-past end of A row
    mov %rbp, %rdx              # rdx = y pointer
.Lp3_8:
    lea 64(%rax), %r10
    cmp %r11, %r10
    ja .Lp3_4                   # loop while 8 doubles remain
    vmovupd (%rax), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vmovupd (%rdx), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    vmovupd 32(%rax), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vmovupd 32(%rdx), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, 32(%rdx)
    add $64, %rax
    add $64, %rdx
    jmp .Lp3_8
.Lp3_4:
    lea 32(%rax), %r10
    cmp %r11, %r10
    ja .Lp3_scal                # one more block of 4?
    vmovupd (%rax), %ymm2
    vmulpd  %ymm4, %ymm2, %ymm2
    vmovupd (%rdx), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx)
    add $32, %rax
    add $32, %rdx
.Lp3_scal:
    cmp %r11, %rax
    jae .Lp3_next
    vmovsd (%rax), %xmm2
    vmulsd %xmm4, %xmm2, %xmm2
    vmovsd (%rdx), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rdx)
    add $8, %rax
    add $8, %rdx
    jmp .Lp3_scal
.Lp3_next:
    add %r14, %rbx              # next row of A
    add $8, %r12                # next tmp element
    dec %rdi
    jnz .Lp3_row

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
