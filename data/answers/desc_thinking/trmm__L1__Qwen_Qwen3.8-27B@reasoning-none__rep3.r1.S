.text
.globl trmm
.type trmm, @function

trmm:
    # Arguments (System V AMD64 ABI):
    # m    -> %rdi
    # n    -> %rsi
    # alpha-> %xmm0
    # A    -> %rdx
    # B    -> %rcx

    # Save all callee-saved registers we plan to use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # Save alpha to memory (we'll use %r10 as a pointer to it on the stack)
    # Let's use a small area on the stack for alpha and other temporaries
    subq    $16, %rsp

    movsd   %xmm0, 0(%rsp)       # store alpha on stack
    movsd   %xmm0, 8(%rsp)       # not needed but keeps alignment, or just one

    # Load arguments into callee-saved registers
    movq    %rdi, %r15           # r15 = m
    movq    %rsi, %r14           # r14 = n
    movq    %rdx, %r13           # r13 = A
    movq    %rcx, %r12           # r12 = B

    # If m <= 1, there is nothing to do (sum from i+1 to m-1 is empty)
    cmpq    $1, %r15
    jle     .Ldone

    # Outer loop: i from 0 to m-2 (if i == m-1, inner sum is empty)
    xorl    %r10d, %r10d         # r10 = i = 0

.Louter:
    # i starts at 0, we process i from 0 to m-2 inclusive
    # If i >= m-1, we're done
    decq    %r15                 # now r15 = m-1 (temporarily, we'll restore)
    cmpq    %r10, %r15
    jge     .Lrestore_m          # if i >= m-1, done with outer
    incq    %r15                 # restore m for inner loop use

    # Inner loop over j: 0 to n-1
    xorl    %r11d, %r11d         # r11 = j = 0

.Lj_loop:
    cmpq    %r14, %r11
    jge     .Lnext_i

    # Compute sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    # Initialize sum = 0
    xorpd   %xmm0, %xmm0         # xmm0 = 0.0 (sum)

    # k starts at i+1
    leaq    1(%r10), %r9         # r9 = k = i + 1

    # Precompute strides:
    # A row stride = m (r15)
    # B row stride = n (r14)
    # We'll iterate k from i+1 to m-1

    # Pointer to A[i][i] is A + i*m + i, but we need A[k][i] for k > i
    # A[k][i] = A + k*m + i
    # Let's set up a running pointer.
    # At k = i+1: A[(i+1)*m + i]
    # We can compute the address for the first k, then add m each iteration.

    # Compute offset for first k (i+1):
    # offset_A = (i+1)*m + i = i*m + m + i
    movq    %r10, %rax
    imulq   %r15, %rax           # rax = i * m
    addq    %r10, %rax           # rax = i*m + i
    addq    %r15, %rax           # rax = i*m + i + m = (i+1)*m + i
    addq    %r13, %rax           # rax = &A[i+1][i]  (first element in sum for A)

    # For B: B[k][j] = B + k*n + j
    # At k = i+1: B[(i+1)*n + j]
    movq    %r10, %rcx
    imulq   %r14, %rcx           # rcx = i * n
    addq    %r11, %rcx           # rcx = i*n + j
    addq    %r14, %rcx           # rcx = i*n + j + n = (i+1)*n + j
    addq    %r12, %rcx           # rcx = &B[i+1][j]  (first element in sum for B)

    # Loop variable: k goes from i+1 to m-1
    # We'll use r9 as k, but actually we can just count how many iterations
    # Number of terms: m - 1 - i
    movq    %r15, %r8
    subq    %r10, %r8            # r8 = m - i
    decq    %r8                   # r8 = m - i - 1 = number of terms in sum

    # If r8 <= 0, sum remains 0
    jle     .Lapply

.Lk_loop:
    # Load A[k][i] from rax
    movsd   (%rax), %xmm1        # xmm1 = A[k][i]

    # Load B[k][j] from rcx
    movsd   (%rcx), %xmm2        # xmm2 = B[k][j]

    # sum += A[k][i] * B[k][j]
    mulsd   %xmm2, %xmm1         # xmm1 = A[k][i] * B[k][j]
    addsd   %xmm1, %xmm0         # xmm0 = sum + product

    # Advance pointers
    addq    %r15, %rax           # rax += m (next row in A)
    addq    %r14, %rcx           # rcx += n (next row in B)

    # Decrement counter
    decq    %r8
    jne     .Lk_loop

.Lapply:
    # Now xmm0 = sum
    # Load B[i][j]: B + i*n + j
    movq    %r10, %rax
    imulq   %r14, %rax           # rax = i * n
    addq    %r11, %rax           # rax = i*n + j
    addq    %r12, %rax           # rax = &B[i][j]

    movsd   (%rax), %xmm1        # xmm1 = B[i][j]

    # B[i][j] = alpha * (B[i][j] + sum)
    addsd   %xmm0, %xmm1         # xmm1 = B[i][j] + sum
    mulsd   0(%rsp), %xmm1       # xmm1 = alpha * (B[i][j] + sum)

    movsd   %xmm1, (%rax)        # store back

    # j++
    addq    $1, %r11
    jmp     .Lj_loop

.Lnext_i:
    addq    $1, %r10
    jmp     .Louter

.Lrestore_m:
    # We decremented r15 in the outer loop check, but we incremented it back
    # if we continued. If we jumped here, r15 was decremented. Restore it.
    incq    %r15

.Ldone:
    # Restore stack
    addq    $16, %rsp

    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

.size trmm, .-trmm
