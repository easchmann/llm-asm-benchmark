# x86-64 Linux, System V calling convention
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# At entry:
#   rdi   = n
#   xmm0  = alpha
#   xmm1  = beta
#   rdx   = A
#   rcx   = B
#   r8    = tmp
#   r9    = x
#   [rsp+8] = y

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    # Save callee-saved registers
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # After 6 pushes (48 bytes), original rsp = current rsp + 48
    # y was at [original_rsp + 8] = [current_rsp + 56]
    mov    %rdi, %r12      # r12 = n
    mov    %rdx, %r13      # r13 = A
    mov    %rcx, %r14      # r14 = B
    mov    %r8,  %r15      # r15 = tmp
    mov    %r9,  %rbx      # rbx = x
    mov    56(%rsp), %r11  # r11 = y

    # Save alpha (xmm0) and beta (xmm1) to stack
    sub    $16, %rsp       # make room for alpha and beta
    movsd  %xmm0, -8(%rsp)   # save alpha
    movsd  %xmm1, -16(%rsp)  # save beta

    # Phase 1: tmp[i] = dot(A[i], x) for i = 0 to n-1
    xor    %eax, %eax      # i = 0
    test   %r12, %r12
    je     .Lend

.Louter1:
    # Compute row start: rcx = A + i * n * 8
    mov    %r12, %rcx
    imul   %rax, %rcx
    shl    $3, %rcx
    lea    (%r13, %rcx), %rcx  # rcx = A + i*n*8 (row base)

    # Compute dot product of rcx (row) and rbx (x) of length n
    # Result in xmm0
    # n is in r12, but we need to preserve it for the outer loop
    # So we pass n in r12 temporarily, but we'll restore it
    # Actually, let's just use r12 and restore after
    mov    %r12, %r10      # save n temporarily? No, let's just use r12
    # The dot product subroutine will clobber r12, so we need to save/restore
    # Or we can make the dot product not clobber r12
    # Let's redesign: the dot product takes n in r10 (saved), row in rcx, x in rbx
    # Result in xmm0. Clobbers: rcx, rdx, rsi, rdi, r8, r9, r10, xmm0-xmm3

    # Save r12 (n) to r10 for the dot product
    mov    %r12, %r10
    call   .Ldotprod

    # Restore r12? No, r12 is still n because we didn't change it
    # But .Ldotprod might have changed r12. Let's ensure it doesn't.
    # Actually, in the plan, we said r12 is n. Let's just use r10 for n in dotprod.

    # Store result to tmp[i]
    mov    %r12, %rcx
    imul   %rax, %rcx
    shl    $3, %rcx
    movsd  %xmm0, (%r15, %rcx)

    inc    %rax
    cmp    %r12, %rax
    jne    .Louter1

    # Phase 2: y[i] = beta * dot(B[i], x) + alpha * tmp[i]
    xor    %eax, %eax      # i = 0

.Louter2:
    # Compute row start for B: rdx = B + i * n * 8
    mov    %r12, %rdx
    imul   %rax, %rdx
    shl    $3, %rdx
    lea    (%r14, %rdx), %rdx  # rdx = B + i*n*8 (row base)

    # Compute dot product of rdx (row) and rbx (x) of length n
    # Move rdx to rcx for the dotprod call
    mov    %rdx, %rcx
    mov    %r12, %r10      # n for dotprod
    call   .Ldotprod

    # xmm0 = dot_B
    # Load tmp[i]
    mov    %r12, %rdx
    imul   %rax, %rdx
    shl    $3, %rdx
    movsd  (%r15, %rdx), %xmm1  # xmm1 = tmp[i]

    # Load alpha and beta
    movsd  -16(%rsp), %xmm2  # xmm2 = beta
    movsd  -8(%rsp),  %xmm3  # xmm3 = alpha

    # y[i] = beta * dot_B + alpha * tmp[i]
    mulsd  %xmm2, %xmm0      # xmm0 = dot_B * beta
    mulsd  %xmm3, %xmm1      # xmm1 = tmp[i] * alpha
    addsd  %xmm1, %xmm0      # xmm0 = beta*dot_B + alpha*tmp[i]

    # Store to y[i]
    mov    %r12, %rdx
    imul   %rax, %rdx
    shl    $3, %rdx
    movsd  %xmm0, (%r11, %rdx)

    inc    %rax
    cmp    %r12, %rax
    jne    .Louter2

.Lend:
    # Restore callee-saved registers
    add    $16, %rsp       # clean up alpha/beta slot
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

# .Ldotprod
# Compute dot product of vector in rcx and vector in rbx, length in r10
# Result in xmm0
# Uses: rcx (row ptr), rbx (x ptr), r10 (n)
# Clobbers: xmm0-xmm3, rdx, rsi, rdi, r8, r9, rcx, rbx
.Ldotprod:
    # Initialize accumulator
    xorpd  %xmm0, %xmm0

    # Save rbx and rcx since we'll modify them, and we need to preserve rbx for outer loop
    # Actually, rbx is x base, which is needed after dotprod returns
    # So we need to save rbx and restore before returning
    push   %rbx
    push   %rcx

    # Now we can use rcx and rbx freely
    # But wait, we already pushed them, so we can modify the registers
    # Let's use rcx and rbx as current pointers

    # Vector loop: process 4 doubles at a time using SSE2
    # We'll use a loop that decrements r10 by 4
    cmp    $4, %r10
    jl     .Ldot_scalar_start

.Ldot_vec_loop:
    movupd (%rcx), %xmm1
    movupd (%rbx), %xmm2
    mulpd  %xmm2, %xmm1
    addpd  %xmm1, %xmm0
    add    $16, %rcx
    add    $16, %rbx
    sub    $4, %r10
    cmp    $4, %r10
    jge    .Ldot_vec_loop

.Ldot_scalar_start:
    # Handle remaining 0-3 elements
    test   %r10, %r10
    je     .Ldot_horizontal

.Ldot_scalar:
    movsd  (%rcx), %xmm1
    movsd  (%rbx), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    add    $8, %rcx
    add    $8, %rbx
    dec    %r10
    jne    .Ldot_scalar

.Ldot_horizontal:
    # Horizontal sum of xmm0 (2 doubles)
    # xmm0 = [a, b], result = a + b
    movhlps %xmm0, %xmm1    # xmm1 = [b, a, ?, ?]
    addpd   %xmm0, %xmm1    # xmm1 = [a+b, a+b, ?, ?]
    movsd   %xmm1, %xmm0    # xmm0 = a+b

    # Restore rcx and rbx
    pop    %rcx
    pop    %rbx
    ret

    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
