.text
.globl gemver
.type gemver, @function

# Function: void gemver(long n, double alpha, double beta, double *A,
#                       const double *u1, const double *v1,
#                       const double *u2, const double *v2,
#                       double *w, double *x, const double *y, const double *z)
#
# System V calling convention:
#   1. long n       -> rdi
#   2. double alpha -> xmm0
#   3. double beta  -> xmm1
#   4. double *A    -> rdx
#   5. const double *u1 -> rcx
#   6. const double *v1 -> r8
#   7. const double *u2 -> r9
#   8. const double *v2 -> [rsp+40] (9th arg)
#   9. double *w    -> [rsp+48] (10th arg)
#  10. double *x    -> [rsp+56] (11th arg)
#  11. const double *y -> [rsp+64] (12th arg)
#  12. const double *z -> [rsp+72] (13th arg)

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    # Save xmm0 (alpha) and xmm1 (beta) to stack since they are caller-saved
    movapd  %xmm0, 0(%rsp)    # alpha
    movapd  %xmm1, 16(%rsp)   # beta

    # Load stack arguments
    movq    144(%rsp), %r15   # v2
    movq    152(%rsp), %r14   # w
    movq    160(%rsp), %r13   # x
    movq    168(%rsp), %r12   # y
    movq    176(%rsp), %rcx   # z (reuse rcx for z later, but let's use r11 for z)
    
    # Let me redo the stack offset calculation:
    # At function entry, rsp points to return address.
    # After 5 pushes (40 bytes), rsp has decreased by 40.
    # After sub $64, rsp has decreased by another 64.
    # Total offset from original rsp = 40 + 64 = 104.
    # Original [rsp+40] (v2) is now at [rsp+40+104] = [rsp+144]
    # Original [rsp+48] (w) is now at [rsp+48+104] = [rsp+152]
    # Original [rsp+56] (x) is now at [rsp+56+104] = [rsp+160]
    # Original [rsp+64] (y) is now at [rsp+64+104] = [rsp+168]
    # Original [rsp+72] (z) is now at [rsp+72+104] = [rsp+176]

    # Current register assignments:
    # r15: v2
    # r14: w
    # r13: x
    # r12: y
    # rcx: z
    # rdx: A
    # r8: v1
    # r9: u2
    # r13: x (already set)
    # Let's assign:
    # rbx: A
    # r12: n (save n)
    # r13: u1
    # r14: v1
    # r15: u2
    # r11: v2
    # r10: w
    # r9: x
    # r8: y
    # rcx: z

    # Wait, I need to be careful. Let me reassign based on the arguments:
    # rdi: n
    # xmm0: alpha (saved)
    # xmm1: beta (saved)
    # rdx: A
    # rcx: u1
    # r8: v1
    # r9: u2
    # r15: v2 (from stack)
    # r14: w (from stack)
    # r13: x (from stack)
    # r12: y (from stack)
    # rcx: z (from stack) -> but rcx was u1. Let me use a different register for z.

    # Let's use:
    # rbx: A
    # r12: n
    # r13: u1
    # r14: v1
    # r15: u2
    # r11: v2
    # r10: w
    # r9: x
    # r8: y
    # rcx: z

    movq    %rdi, %r12       # n
    movq    %rdx, %rbx       # A
    movq    %rcx, %r13       # u1
    movq    %r8, %r14        # v1
    movq    %r9, %r15        # u2
    movq    %r15, %r11       # v2 (already loaded)
    movq    %r14, %r10       # w (already loaded)
    movq    %r13, %r9        # x (already loaded)
    movq    %r12, %r8        # y (already loaded)
    # rcx is already z

    # Step 1: A += u1 * v1^T + u2 * v2^T
    # For each row i:
    #   For each col j:
    #     A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]

    xorl    %eax, %eax       # i = 0
.step1_outer:
    cmpq    %r12, %rax
    jge     .step2_start

    # Compute row offset: i * n * 8
    movq    %rax, %rdx
    imulq   %r12, %rdx       # rdx = i * n
    leaq    0(%rbx, %rdx, 8), %rdx  # rdx = A + i*n*8 (row pointer)

    # Load u1[i] and u2[i]
    movsd   0(%r13, %rax, 8), %xmm0  # u1i
    movsd   0(%r15, %rax, 8), %xmm1  # u2i

    # Inner loop for columns j
    xorl    %edx, %edx       # j = 0
.step1_inner:
    cmpq    %r12, %rdx
    jge     .step1_next_i

    # A[i,j] += u1i*v1[j] + u2i*v2[j]
    # A[i,j] is at rdx_row + j*8, where rdx_row = rbx + i*n*8
    # We need to recompute or save row pointer. Let's save it.
    # Actually, rdx is j. Let's use r10 for row pointer? No, r10 is w.
    # Let's use a temporary register. We have r11 (v2), r10 (w), r9 (x), r8 (y).
    # Let's use r10 temporarily? No, let's just recompute or use lea.

    # Let me use r10 as a temporary row pointer, but we need to save w.
    # Alternatively, we can just use the fact that row_ptr = rbx + i*n*8.
    # Let's compute it again or save it.
    # Actually, let's just use lea in the inner loop, but that's inefficient.
    # Let's save row_ptr in r10 (temporarily overwriting w, but we'll reload it).
    # No, let's just use a different approach: compute offset directly.

    # A[i,j] is at rbx + (i*n + j)*8
    # We have rax = i, rdx = j, r12 = n
    # offset = (i*n + j)*8
    # Let's compute i*n first, then add j.
    # Actually, we already have rdx = j. Let's compute i*n separately.
    # This is getting complex. Let's just use lea.

    # Let me use r10 as row_ptr. We'll save w to stack if needed, but let's just reload it later.
    # Actually, let's just use a local variable on stack for row_ptr.
    # Or better: let's just recompute the address each time. It's simple.

    # A[i,j] address: rbx + (rax * r12 + rdx) * 8
    # Let's use lea:
    movq    %rax, %r10
    imulq   %r12, %r10       # r10 = i * n
    addq    %rdx, %r10       # r10 = i * n + j
    leaq    0(%rbx, %r10, 8), %r10  # r10 = &A[i,j]

    # Load A[i,j]
    movsd   0(%r10), %xmm2
    # Load v1[j]
    movsd   0(%r14, %rdx, 8), %xmm3
    # Load v2[j]
    movsd   0(%r11, %rdx, 8), %xmm4

    # Compute u1i*v1[j] + u2i*v2[j]
    mulsd   %xmm3, %xmm0     # xmm0 = u1i * v1[j]
    mulsd   %xmm4, %xmm1     # xmm1 = u2i * v2[j]
    addsd   %xmm1, %xmm0     # xmm0 = u1i*v1[j] + u2i*v2[j]
    addsd   %xmm0, %xmm2     # xmm2 = A[i,j] + ...

    # Store back
    movsd   %xmm2, 0(%r10)

    incq    %rdx
    jmp     .step1_inner

.step1_next_i:
    incq    %rax
    jmp     .step1_outer

.step2_start:
    # Step 2: x[i] += beta * (A^T * y)[i] + z[i]
    # (A^T * y)[i] = sum_{j=0}^{n-1} A[j, i] * y[j]
    # So: x[i] = x[i] + z[i] + beta * sum_{j=0}^{n-1} A[j, i] * y[j]

    xorl    %eax, %eax       # i = 0
.step2_outer:
    cmpq    %r12, %rax
    jge     .step3_start

    # Initialize accumulator to 0
    xorpd   %xmm0, %xmm0     # acc = 0.0

    # Inner loop: j from 0 to n-1
    xorl    %edx, %edx       # j = 0
.step2_inner:
    cmpq    %r12, %rdx
    jge     .step2_compute

    # A[j, i] is at rbx + (j*n + i)*8
    # y[j] is at r8 + j*8
    movq    %rdx, %r10
    imulq   %r12, %r10       # r10 = j * n
    addq    %rax, %r10       # r10 = j * n + i
    leaq    0(%rbx, %r10, 8), %r10  # r10 = &A[j,i]

    movsd   0(%r10), %xmm1   # A[j,i]
    movsd   0(%r8, %rdx, 8), %xmm2  # y[j]
    mulsd   %xmm2, %xmm1     # xmm1 = A[j,i] * y[j]
    addsd   %xmm1, %xmm0     # acc += A[j,i] * y[j]

    incq    %rdx
    jmp     .step2_inner

.step2_compute:
    # x[i] += z[i] + beta * acc
    # Load beta
    movapd  16(%rsp), %xmm1  # beta
    mulsd   %xmm0, %xmm1     # xmm1 = beta * acc

    # Load z[i]
    movsd   0(%rcx, %rax, 8), %xmm2  # z[i]
    addsd   %xmm2, %xmm1     # xmm1 = beta*acc + z[i]

    # Load x[i]
    movsd   0(%r9, %rax, 8), %xmm3  # x[i]
    addsd   %xmm1, %xmm3     # xmm3 = x[i] + beta*acc + z[i]

    # Store back
    movsd   %xmm3, 0(%r9, %rax, 8)

    incq    %rax
    jmp     .step2_outer

.step3_start:
    # Step 3: w[i] += alpha * (A * x)[i]
    # (A * x)[i] = sum_{j=0}^{n-1} A[i, j] * x[j]
    # So: w[i] = w[i] + alpha * sum_{j=0}^{n-1} A[i, j] * x[j]

    xorl    %eax, %eax       # i = 0
.step3_outer:
    cmpq    %r12, %rax
    jge     .done

    # Initialize accumulator to 0
    xorpd   %xmm0, %xmm0     # acc = 0.0

    # Inner loop: j from 0 to n-1
    xorl    %edx, %edx       # j = 0
.step3_inner:
    cmpq    %r12, %rdx
    jge     .step3_compute

    # A[i, j] is at rbx + (i*n + j)*8
    # x[j] is at r9 + j*8
    movq    %rax, %r10
    imulq   %r12, %r10       # r10 = i * n
    addq    %rdx, %r10       # r10 = i * n + j
    leaq    0(%rbx, %r10, 8), %r10  # r10 = &A[i,j]

    movsd   0(%r10), %xmm1   # A[i,j]
    movsd   0(%r9, %rdx, 8), %xmm2  # x[j]
    mulsd   %xmm2, %xmm1     # xmm1 = A[i,j] * x[j]
    addsd   %xmm1, %xmm0     # acc += A[i,j] * x[j]

    incq    %rdx
    jmp     .step3_inner

.step3_compute:
    # w[i] += alpha * acc
    # Load alpha
    movapd  0(%rsp), %xmm1   # alpha
    mulsd   %xmm0, %xmm1     # xmm1 = alpha * acc

    # Load w[i]
    movsd   0(%r10, %rax, 8), %xmm2  # w[i]
    addsd   %xmm1, %xmm2     # xmm2 = w[i] + alpha*acc

    # Store back
    movsd   %xmm2, 0(%r10, %rax, 8)

    incq    %rax
    jmp     .step3_outer

.done:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
