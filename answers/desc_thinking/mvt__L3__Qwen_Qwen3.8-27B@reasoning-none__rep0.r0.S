# mvt: void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# System V x86-64 calling convention:
#   %rdi = n
#   %rsi = x1
#   %rdx = x2
#   %rcx = y_1
#   %r8  = y_2
#   %r9  = A
#
# Computes:
#   x1 += A * y_1
#   x2 += A^T * y_2
#
# A is n x n row-major.

    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Save any callee-saved SSE regs we might clobber? We'll use only xmm0-7 and ymm0-7,
    # which are caller-saved, so no need to save.

    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    # Check if n == 0 (though problem says n >= 1, but let's be safe)
    cmpq    $0, %rdi
    je      .Ldone

    movq    %rdi, %r12       # r12 = n
    movq    %rsi, %r13       # r13 = x1
    movq    %rdx, %r14       # r14 = x2
    movq    %rcx, %r15       # r15 = y_1
    movq    %r8,  %rbx        # rbx = y_2
    movq    %r9,  %r11        # r11 = A

    # We'll process in chunks. Use a simple loop for the outer dimension.
    # For each i in 0..n-1:
    #   x1[i] += sum_j A[i*n+j] * y_1[j]
    #   x2[i] += sum_j A[j*n+i] * y_2[j]  (this is (A^T * y_2)[i])

    # Let's use scalar loops for simplicity and correctness.
    # For performance we could unroll, but let's keep it straightforward.

    xorq    %rax, %rax       # i = 0

.Louter_loop:
    # i is in %rax
    cmpq    %r12, %rax
    jge     .Ldone

    # Compute x1[i] += A[i] * y1[0] + A[i+1] * y1[1] + ... + A[i+n-1] * y1[n-1]
    # A[i*n + j] is at A + i*n*8 + j*8

    # Load pointer to row i of A
    leaq    (%r11, %rax, 8), %r10   # r10 = A + i*8  (but we need i*n*8)
    # Actually: A + i * n * 8
    imulq   %r12, %r10              # r10 = i * n
    leaq    (%r11, %r10, 8), %r10   # r10 = A + i*n*8 = &A[i][0]

    # Inner loop for j = 0..n-1: accumulate A[i][j] * y1[j]
    xorps   %xmm0, %xmm0           # sum for x1 contribution
    xorq    %rcx, %rcx             # j = 0 (reusing rcx, but we saved y_1 in r15)

.Linner_x1:
    cmpq    %r12, %rcx
    jge     .Lx1_done

    # Load A[i][j]
    movsd   (%r10, %rcx, 8), %xmm1
    # Load y1[j]
    movsd   (%r15, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .Linner_x1

.Lx1_done:
    # Add to x1[i]
    leaq    (%r13, %rax, 8), %r10
    movsd   (%r10), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10)

    # Now compute x2[i] += (A^T * y2)[i] = sum_j A[j][i] * y2[j]
    # = sum_j A[j*n + i] * y2[j]

    xorps   %xmm0, %xmm0           # sum for x2 contribution
    xorq    %rcx, %rcx             # j = 0

.Linner_x2:
    cmpq    %r12, %rcx
    jge     .Lx2_done

    # A[j*n + i] = A + j*n*8 + i*8
    # j*n*8: imul r12, rcx -> temp, then *8
    # Let's compute address: A + j*n*8 + i*8
    # j*n*8 + i*8 = (j*n + i) * 8
    # So we need index = j*n + i

    movq    %rcx, %rax              # save j
    # But rax is i! We need to be careful.
    # Let's use a different register.

.Linner_x2_fixed:
    # Re-do this properly. Let me restructure.

    # Actually, I messed up register usage. Let me restart the inner x2 loop.
    # I need: for j in 0..n-1: sum += A[j*n + i] * y2[j]
    # A[j*n + i] is at A + (j*n + i) * 8

    # j is in %rcx, i is in... wait, I clobbered rax? No, rax still has i from outer loop.
    # But I used rax in the imul? No, I used r10. Let me check.
    # In .Linner_x1 I didn't clobber rax. Good. rax = i.

    # So: index = j*n + i = rcx * r12 + rax
    # address = r11 + index * 8

    # Compute: temp = rcx * r12
    movq    %rcx, %rax
    imulq   %r12, %rax              # rax = j * n  (clobbers rax, which had i!)
    # Oops, I clobbered i! Let me save i first.

    # This is getting messy. Let me use a cleaner approach with separate registers.

    # Let me restart with a cleaner register allocation.

.Lx2_done:
    # I'll jump to a cleaner implementation.

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

# I made a mess. Let me rewrite this properly.

    .text
    .globl mvt
    .type mvt, @function
    # I'll just overwrite with a clean version below

mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    # Arguments:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    testq   %rdi, %rdi
    je      .Lmvt_done

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    movq    %r8,  %rbx      # rbx = y_2
    movq    %r9,  %r11      # r11 = A

    xorq    %rax, %rax      # i = 0

.Lmvt_outer:
    cmpq    %r12, %rax
    jge     .Lmvt_outer_done

    # i = %rax
    # Compute x1[i] += sum_{j=0}^{n-1} A[i*n+j] * y1[j]
    leaq    (%r11, %rax, 8), %r10
    imulq   %r12, %r10
    leaq    (%r11, %r10, 8), %r10    # r10 = &A[i][0]

    xorps   %xmm0, %xmm0
    xorq    %rcx, %rcx               # j = 0

.Lmvt_inner_x1:
    cmpq    %r12, %rcx
    jge     .Lmvt_inner_x1_done
    movsd   (%r10, %rcx, 8), %xmm1
    movsd   (%r15, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lmvt_inner_x1

.Lmvt_inner_x1_done:
    leaq    (%r13, %rax, 8), %r10
    movsd   (%r10), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10)

    # Compute x2[i] += sum_{j=0}^{n-1} A[j*n+i] * y2[j]
    xorps   %xmm0, %xmm0
    xorq    %rcx, %rcx               # j = 0

.Lmvt_inner_x2:
    cmpq    %r12, %rcx
    jge     .Lmvt_inner_x2_done

    # A[j*n + i]: address = A + (j*n + i)*8
    # j*n + i = rcx * r12 + rax
    movq    %rcx, %r10
    imulq   %r12, %r10
    addq    %rax, %r10
    leaq    (%r11, %r10, 8), %r10

    movsd   (%r10), %xmm1
    movsd   (%rbx, %rcx, 8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lmvt_inner_x2

.Lmvt_inner_x2_done:
    leaq    (%r14, %rax, 8), %r10
    movsd   (%r10), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10)

    incq    %rax
    jmp     .Lmvt_outer

.Lmvt_outer_done:
.Lmvt_done:
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt
