    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# System V AMD64 ABI:
#   m     -> %rdi
#   n     -> %rsi
#   alpha -> %xmm0
#   A     -> %rdx
#   B     -> %rcx
#
# Memory layout (row-major):
#   A[k][i] = A + (k*m + i)*8          (A has m columns)
#   B[i][j] = B + (i*n + j)*8          (B has n columns)
#
# Semantics:
#   for i = 0 .. m-1:
#       B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i]*B[k][j] )
#
# Strategy (processing rows i in increasing order so that rows k > i are
# still untouched when row i is read/written):
#   1. Scale B[i][:]  by alpha in place.
#   2. For each k = i+1 .. m-1:
#          B[i][:] += (alpha * A[k][i]) * B[k][:]
#   Row B[k][:] for k > i is still the original input row at the time row i
#   is processed (we advance i strictly upward), so B[i] ends up as
#       alpha*(orig B[i] + sum_{k>i} A[k][i]*orig B[k])
#   which is exactly the required value.
#
# The inner loop uses AVX 4-wide (256-bit) vector operations with a
# scalar tail loop to handle any n.

trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Basic sanity: bail out if m <= 0 or n <= 0 (guaranteed to be >= 1
    # per spec, but this costs nothing and keeps the code safe).
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    mov     %rdi, %r12          # r12 = m
    mov     %rsi, %r13          # r13 = n
    mov     %rdx, %r14          # r14 = A
    mov     %rcx, %r15          # r15 = B

    # alpha lives in %xmm8 (callee-saved copy); broadcast of alpha lives in %ymm9.
    movsd   %xmm0, %xmm8
    vbroadcastsd %xmm8, %ymm9

    # ------------------------------------------------------------------
    # Outer loop over rows i of B:  i = 0 .. m-1
    # ------------------------------------------------------------------
    xor     %rbx, %rbx          # rbx = i
.Li_loop:
    # Pointer to B[i][0]
    mov     %rbx, %rax
    imul    %r13, %rax          # rax = i * n
    lea     (%r15, %rax, 8), %r8    # r8 = &B[i][0]

    # ---------------- (1) scale row B[i][:] by alpha -------------------
    mov     %r8, %rsi           # rsi = &B[i][0]

    mov     %r13, %rax
    shr     $2, %rax            # rax = n / 4  (256-bit blocks)
    jz      .Lrest_scale
.Lscale_loop:
    vmulpd  %ymm9, (%rsi), %ymm0
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    dec     %rax
    jnz     .Lscale_loop
.Lrest_scale:
    mov     %r13, %rax
    and     $3, %rax            # rax = n % 4  (scalar tail)
    jz      .Lscale_done
.Lsc_tail:
    mulsd   %xmm8, (%rsi)
    add     $8, %rsi
    dec     %rax
    jnz     .Lsc_tail
.Lscale_done:

    # ---------------- (2) accumulate rows k = i+1 .. m-1 ---------------
    lea     1(%rbx), %r9        # r9 = k
.Lk_loop:
    cmp     %r12, %r9
    jge     .Lk_loop_end

    # c = alpha * A[k][i];  A[k][i] = A + (k*m + i)*8
    mov     %r9, %rax
    imul    %r12, %rax          # rax = k * m
    add     %rbx, %rax          # rax = k*m + i
    movsd   (%r14, %rax, 8), %xmm1
    mulsd   %xmm8, %xmm1        # xmm1 = alpha * A[k][i]
    vbroadcastsd %xmm1, %ymm11

    # Pointer to B[k][0]
    mov     %r9, %rax
    imul    %r13, %rax          # rax = k * n
    lea     (%r15, %rax, 8), %r10   # r10 = &B[k][0]

    # Inner loop:  B[i][:] += c * B[k][:]
    mov     %r8, %rsi           # rsi = &B[i][0]
    mov     %r10, %rdx          # rdx = &B[k][0]

    mov     %r13, %rax
    shr     $2, %rax
    jz      .Lrest_acc
.Lacc_loop:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm11, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    add     $32, %rdx
    dec     %rax
    jnz     .Lacc_loop
.Lrest_acc:
    mov     %r13, %rax
    and     $3, %rax
    jz      .Lacc_done
.Lac_tail:
    movsd   (%rsi), %xmm0
    movsd   (%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rsi)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rax
    jnz     .Lac_tail
.Lacc_done:

    inc     %r9
    jmp     .Lk_loop
.Lk_loop_end:

    inc     %rbx
    cmp     %r12, %rbx
    jl      .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack, "", @progbits
