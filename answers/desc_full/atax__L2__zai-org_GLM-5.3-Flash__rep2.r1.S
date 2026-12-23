# atax: y = A^T (A x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# A: m x n row-major, x: len n, y: len n (output), tmp: len m (scratch)
# GNU as, AT&T syntax, System V x86-64. Uses AVX (no FMA needed, no AVX-512).

    .text
    .globl  atax
    .type   atax, @function
    .p2align 4
atax:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Move args into callee-saved registers
    movq    %rdi, %rbp          # rbp = m
    movq    %r9,  %rdi          # rdi = base of tmp (kept for Phase 2)
    movq    %rsi, %rbx          # rbx = n
    movq    %rdx, %r12          # r12 = A
    movq    %rcx, %r13          # r13 = x
    movq    %r8,  %r14          # r14 = y
    movq    %r9,  %r15          # r15 = tmp (output ptr, advances)

# ============================================================
# Phase 1: tmp[i] = sum_j A[i*n + j] * x[j]
# ============================================================
    movq    %r12, %rax          # rax = pointer to current row of A
    movq    %rbp, %r10          # r10 = rows remaining
.Lrow_loop:
    leaq    -4(%rbx), %r9       # r9 = n - 4 (vector loop limit, signed)
    vxorpd  %ymm0, %ymm0, %ymm0 # ymm0 = vector accumulator (4 doubles)
    vxorpd  %xmm3, %xmm3, %xmm3 # xmm3 = scalar accumulator (remainder)
    xorl    %r11d, %r11d        # r11 = j = 0

.Lrow_vec:
    cmpq    %r9, %r11
    jg      .Lrow_rem
    vmovupd (%r13,%r11,8), %ymm1        # ymm1 = x[j..j+3]
    vmovupd (%rax,%r11,8), %ymm2        # ymm2 = A[i*n+j .. +3]
    vmulpd  %ymm1, %ymm2, %ymm1         # ymm1 = row * x
    vaddpd  %ymm1, %ymm0, %ymm0         # acc += row * x
    addq    $4, %r11
    jmp     .Lrow_vec

.Lrow_rem:
    cmpq    %rbx, %r11
    jge     .Lrow_reduce
    vmovsd  (%r13,%r11,8), %xmm1        # x[j]
    vmovsd  (%rax,%r11,8), %xmm2        # A[i*n+j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3
    incq    %r11
    jmp     .Lrow_rem

.Lrow_reduce:
    vextractf128 $1, %ymm0, %xmm1       # xmm1 = [a2, a3]
    vaddpd  %xmm1, %xmm0, %xmm1         # xmm1 = [a0+a2, a1+a3]
    vpermilpd $1, %xmm1, %xmm2          # xmm2 = [a1+a3, -]
    vaddsd  %xmm2, %xmm1, %xmm1         # full vector sum
    vaddsd  %xmm3, %xmm1, %xmm1         # plus scalar remainder
    vmovsd  %xmm1, (%r15)               # tmp[i] = result
    addq    $8, %r15
    leaq    (%rax,%rbx,8), %rax         # advance to next row of A
    decq    %r10
    jne     .Lrow_loop

# ============================================================
# Zero y (length n)
# ============================================================
    movq    %r14, %rax
    movq    %rbx, %r11
    vxorpd  %ymm2, %ymm2, %ymm2
.Lzero_vec:
    cmpq    $4, %r11
    jl      .Lzero_rem
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    subq    $4, %r11
    jmp     .Lzero_vec
.Lzero_rem:
    testq   %r11, %r11
    jle     .Lzero_done
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    decq    %r11
    jmp     .Lzero_rem
.Lzero_done:

# ============================================================
# Phase 2: for each i: y[j] += A[i*n + j] * tmp[i], j = 0..n-1
# ============================================================
    movq    %rdi, %r15          # FIX: restart tmp at tmp[0]
    movq    %r12, %rax          # rax = pointer to current row of A
    movq    %rbp, %r10          # r10 = rows remaining
.Lacc_loop:
    vbroadcastsd (%r15), %ymm0         # ymm0 = tmp[i]
    addq    $8, %r15
    leaq    -4(%rbx), %r9              # vector loop limit
    xorl    %r11d, %r11d               # j = 0

.Lacc_vec:
    cmpq    %r9, %r11
    jg      .Lacc_rem
    vmovupd (%r14,%r11,8), %ymm1       # ymm1 = y[j..j+3]
    vmovupd (%rax,%r11,8), %ymm2       # ymm2 = A[i*n+j .. +3]
    vmulpd  %ymm0, %ymm2, %ymm2        # ymm2 = A * tmp[i]
    vaddpd  %ymm2, %ymm1, %ymm1        # ymm1 = y + A * tmp[i]
    vmovupd %ymm1, (%r14,%r11,8)
    addq    $4, %r11
    jmp     .Lacc_vec

.Lacc_rem:
    cmpq    %rbx, %r11
    jge     .Lacc_next
    vmovsd  (%r14,%r11,8), %xmm1       # y[j]
    vmovsd  (%rax,%r11,8), %xmm2       # A[i*n+j]
    vmulsd  %xmm0, %xmm2, %xmm2        # * tmp[i] (low lane of ymm0)
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%r11,8)
    incq    %r11
    jmp     .Lacc_rem

.Lacc_next:
    leaq    (%rax,%rbx,8), %rax        # advance to next row of A
    decq    %r10
    jne     .Lacc_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
