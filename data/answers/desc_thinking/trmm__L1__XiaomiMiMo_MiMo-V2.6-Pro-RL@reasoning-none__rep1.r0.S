    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# SysV ABI: m -> %rdi, n -> %rsi, alpha -> %xmm0, A -> %rdx, B -> %rcx
#
# Data layout: row-major. B has n columns -> B[i][j] at B + i*n*8 + j*8.
# B is m rows of n doubles.
#
# Algorithm: for each row i = m-1 down to 0 (innermost must run first for
# correctness of the cumulative update, but since the given loop order is
# row i = 0 .. m-1 and we can't reorder, we use the transposed approach:
# actually the specified order is i from 0 to m-1 and each B[i][j] depends
# on B[k][j] for k > i. So we must process rows in decreasing order of i,
# which is NOT the given order... wait, let's re-read.)
#
# The spec: "for each row i of B, in increasing order: B[i][j] <- alpha *
# (B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j])".
#
# This is well-defined even in increasing i order because B[k][j] for k > i
# refers to rows already... no, k > i means rows NOT yet processed in
# increasing order. But since B[k][j] is used as current (input) value,
# and we would be overwriting B[i][j] which is a DIFFERENT row from B[k][j],
# overwriting B[k][j] for k > i happens AFTER B[i][j] is computed (when we
# later reach row k). Actually no: when computing B[i][j], we read B[k][j]
# for k > i. Those rows are not yet overwritten (we go i increasing). So the
# result is well-defined and matches reading original B rows k > i and
# reading B[i][j] before overwriting. But careful: when we later process row
# k, we overwrite B[k][j] after having used its ORIGINAL value in all
# earlier rows' sums. So this is a FORWARD accumulate where each output row
# is a linear combo of input rows i..m-1 (upper triangular in k >= i).
#
# Equivalently: output row i = alpha * (input row i + sum_{k>i} A[k][i] *
# input row k). This is a matrix multiply output = alpha * L^T * input
# where L is unit lower triangular... anyway, we just implement it directly.
#
# We'll do: for i = 0 .. m-1:
#   for each row k = i+1 .. m-1:  (read-only from B, since B[k] not written yet)
#     B[i][j] += A[k][i] * B[k][j]
#   B[i][j] *= alpha
# But this is O(m^2 n) with random writes to B[i].
#
# Better: since we want to avoid re-reading B[i] writes and j-loop inner,
# we can iterate j in outer and process all i's, but reads/writes
# interleave. Hmm. Simplest correct approach: process i from m-1 downto 0
# and accumulate into B[i] using rows below it (still original since not yet
# written), then multiply by alpha. This uses no temporaries and is safe
# because B[k] for k > i is unmodified when we write B[i].
#
# Wait: if i goes from m-1 downto 0, then when writing B[i], rows k > i are
# unmodified (we haven't touched them yet since we've only touched rows
# m-1, m-2, ..., i+1). Oh no, we HAVE touched rows i+1..m-1 already (we
# wrote to them). So B[k] for k>i is already modified! That breaks it.
#
# So we must process i in INCREASING order: when we write B[i], rows k>i
# are still original. Consistent with the spec's order.
#
# Algorithm (increasing i):
#   r_i := alpha * B[i][:]
#   for k = i+1 .. m-1:
#     r_i += alpha * A[k][i] * B[k][:]
#   write r_i to B[i][:]
#
# But we can't have a temp for r_i of size n... actually we can accumulate
# directly in B[i] after reading its original value. Steps for row i:
#   1. Scale B[i][:] by alpha (in-place).
#   2. For each k > i: B[i][:] += (alpha * A[k][i]) * B[k][:].
# Since B[k][:] for k > i is unmodified (still original) at the time row i
# is being processed (we're going i increasing), this gives:
#   B[i] = alpha * B[i]_orig + sum_{k>i} (alpha*A[k][i]) * B[k]_orig
# which is exactly alpha * (B[i] + sum A[k][i]*B[k]). 
#
# And crucially, when we later process row k, we'll scale B[k] by alpha and
# add contributions from rows > k. That's fine.
#
# Complexity O(m^2 n / 8) with AVX ops.
#
# Implementation:
#   for i = 0 .. m-1:
#     scale B row i by alpha
#     for k = i+1 .. m-1:
#       c = alpha * A[k*i_stride + i]   # A[k][i] at A + k*m*8 + i*8
#       B[i][j] += c * B[k][j]  for j=0..n-1
#
# Note: A[k][i] index = k*m + i since A has m columns.

trmm:
    # Save callee-saved registers we'll use
    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Check m>=1, n>=1. They are guaranteed, but we bail if 0 anyway as a safety.
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    mov     %rdi, %r12          # r12 = m
    mov     %rsi, %r13          # r13 = n
    mov     %rdx, %r14          # r14 = A
    mov     %rcx, %r15          # r15 = B
    movsd   %xmm0, %xmm8        # xmm8 = alpha

    # i_loop: i = 0 .. m-1
    xor     %rdi, %rdi          # rdi = i
.Li_loop:
    # compute B row i base pointer: B + i*n*8
    mov     %rdi, %rax
    imul    %r13, %rax          # rax = i*n
    lea     (%r15, %rax, 8), %r8   # r8 = &B[i][0]

    # --- scale B[i][:] by alpha ---
    mov     %r13, %rcx          # rcx = n (counter)
    # Broadcast alpha to ymm9 (AVX)
    vbroadcastsd %xmm8, %ymm9
    mov     %r8, %rsi           # rsi = ptr
    # four doubles at a time
    mov     %r13, %rax
    shr     $2, %rax            # rax = n/4
    jz      .Lrest_scale
.Lscale_loop:
    vmulpd  %ymm9, (%rsi), %ymm0
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    dec     %rax
    jnz     .Lscale_loop
    # fix up counter
.Lrest_scale:
    mov     %r13, %rax
    and     $3, %rax            # rax = n%4
    jz      .Lscale_done
.Lsc_tail:
    mulsd   %xmm8, (%rsi)
    add     $8, %rsi
    dec     %rax
    jnz     .Lsc_tail
.Lscale_done:

    # --- accumulate k = i+1 .. m-1 ---
    lea     1(%rdi), %r9        # r9 = k
.Lk_loop:
    cmp     %r12, %r9
    jge     .Lk_loop_end

    # c = alpha * A[k][i]   -- A[k][i] at A + (k*m + i)*8
    mov     %r9, %rax
    imul    %r12, %rax          # rax = k*m
    add     %rdi, %rax          # rax = k*m + i
    movsd   (%r14, %rax, 8), %xmm1
    mulsd   %xmm8, %xmm1        # xmm1 = c
    vbroadcastsd %xmm1, %ymm11

    # B[k] row base: B + k*n*8
    mov     %r9, %rax
    imul    %r13, %rax
    lea     (%r15, %rax, 8), %r10  # r10 = &B[k][0]

    # B[i] row base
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
    add     $32, %rdx
    add     $32, %rsi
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

    inc     %rdi
    cmp     %r12, %rdi
    jl      .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack, "", @progbits
