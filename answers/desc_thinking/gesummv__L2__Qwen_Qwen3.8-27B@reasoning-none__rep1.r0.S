# x86-64 Linux, AT&T syntax
# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
#
# System V calling convention:
#   %rdi = n
#   %rsi = alpha (as double in xmm0? No, double args are passed in registers xmm0, xmm1 for first two float/double)
#   Actually, let me reconsider. In System V AMD64 ABI, floating-point arguments are passed in SSE registers in order:
#   First double arg in %xmm0, second in %xmm1, etc.
#   Integer args in %rdi, %rsi, %rdx, %rcx, %r8, %r9.
#
# So:
#   %rdi = n (long)
#   %xmm0 = alpha (double)
#   %xmm1 = beta (double)
#   %rdx = A pointer
#   %rcx = B pointer
#   %r8 = tmp pointer
#   %r9 = x pointer
#   %stack = y pointer (7th arg, at [rsp+8] after push rbp? Actually, 6 args in registers, 7th on stack)
#
# Let me re-examine the argument order:
#   void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
#
# Args in order:
#   1: n (long) -> %rdi
#   2: alpha (double) -> %xmm0
#   3: beta (double) -> %xmm1
#   4: A (ptr) -> %rdx
#   5: B (ptr) -> %rcx
#   6: tmp (ptr) -> %r8
#   7: x (ptr) -> %r9
#   8: y (ptr) -> 8th arg, which is on the stack. Since first 6 int/ptr args use rdi,rsi,rdx,rcx,r8,r9, and 2 float args use xmm0,xmm1.
#
# Wait, the ABI passes integer and pointer arguments in: %rdi, %rsi, %rdx, %rcx, %r8, %r9. Floating point in %xmm0-7.
# But here we have: n (int), alpha (float), beta (float), A (ptr), B (ptr), tmp (ptr), x (ptr), y (ptr).
#
# The integer/pointer args are: n, A, B, tmp, x, y = 6 args
# The float args are: alpha, beta = 2 args
#
# So:
#   %rdi = n
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdx = A
#   %rcx = B
#   %r8 = tmp
#   %r9 = x
#   %rsp+8 (or wherever) = y (the 7th integer/pointer arg, 8th overall arg)
#
# Actually, the 7th integer/pointer arg goes on the stack. The stack position is %rsp+8 (after the return address, assuming no push yet). Let me be careful.
#
# On function entry, the caller has pushed the return address. The 8th argument (y) is at [%rsp+8].

.text
.globl gesummv
.type gesummv, @function

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # Save arguments
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rdx = A
    # %rcx = B
    # %r8 = tmp
    # %r9 = x
    # y is at [%rsp+40] (after 7 pushes + original rsp offset)
    # Let me recalculate: we pushed rbp, rbx, r12, r13, r14, r15, r11, r10 = 8 pushes
    # So the 8th arg (y) is at %rsp + 8*8 + 8 = %rsp + 72
    # Wait: after push rbp, rsp decreased by 8. Then 7 more pushes = 56 bytes. Total 64 bytes from original rsp.
    # The 8th arg was at original rsp + 8. So now it's at current rsp + 64 + 8 = current rsp + 72.

    movq    %rdi, %r10      # r10 = n
    movq    %rdx, %r11      # r11 = A
    movq    %rcx, %r12      # r12 = B
    movq    %r8, %r13       # r13 = tmp
    movq    %r9, %r14       # r14 = x
    movq    72(%rsp), %r15  # r15 = y
    movsd   %xmm0, 80(%rsp) # save alpha
    movsd   %xmm1, 88(%rsp) # save beta

    # r10 = n, r11 = A, r12 = B, r13 = tmp, r14 = x, r15 = y
    # We need to compute: y = alpha * A*x + beta * B*x
    # First compute A*x, store in tmp
    # Then compute B*x
    # Then y = alpha*tmp + beta*(B*x)

    # If n == 0, we're done (but problem says n >= 1, so we can assume n >= 1)
    cmpq    $0, %r10
    je      .Ldone

    # Compute A*x into tmp
    # For each row i of A (i = 0 to n-1):
    #   tmp[i] = sum_j A[i][j] * x[j]
    movq    %r10, %rcx      # outer loop counter i = n down to 1
    xorq    %rax, %rax      # i = 0

.Louter_A:
    # Compute dot product of row i of A with x
    # Row i of A starts at A + i*n*8
    # We compute sum = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    # Use SSE2 for dot product of doubles

    leaq    0(%r11), %rsi   # rsi = A + i*n*8, we'll update i
    # Actually, let me use a different approach. Let me keep track of i in rax.

    # i is in rax, we need pointer to A[i*n]
    # A + i * n * 8
    # We have r10 = n, r11 = A
    # Compute offset: i * n * 8

    # Let's reload i since we used rax as counter. Actually rax still has i from previous iteration? No, rax was set to 0 and incremented.
    # Let me use a cleaner approach.

    # Actually, I'll restructure. Let me use rsi for the loop index i.

    # Restart with cleaner registers
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %rbx
    popq    %rbp
    ret

# Let me restart with a cleaner approach.

.text
.globl gesummv
.type gesummv, @function

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    # Save xmm registers too for alpha and beta
    subq    $16, %rsp    # extra space for xmm saves

    # Arguments:
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rdx = A
    # %rcx = B
    # %r8 = tmp
    # %r9 = x
    # 8th arg y is at original rsp + 8, which is now at %rsp + 8*8 + 8 + 16 = ... let me calculate
    # After pushes: rbp(8), rbx(8), r12(8), r13(8), r14(8), r15(8), r11(8), r10(8) = 64 bytes
    # Then subq 16 = another 16
    # Total offset from original rsp = 80
    # The 8th arg was at original rsp + 8, so now at %rsp + 80 + 8 = %rsp + 88

    movq    %rdi, %r10      # r10 = n
    movq    %rdx, %r11      # r11 = A
    movq    %rcx, %r12      # r12 = B
    movq    %r8, %r13       # r13 = tmp
    movq    %r9, %r14       # r14 = x
    movq    88(%rsp), %r15  # r15 = y

    # Save alpha and beta in memory
    movsd   %xmm0, 96(%rsp)   # alpha
    movsd   %xmm1, 104(%rsp)  # beta

    # r10=n, r11=A, r12=B, r13=tmp, r14=x, r15=y

    # If n==0, skip (but n>=1 per problem)
    cmpq    $0, %r10
    je      .Lcleanup

    # Compute A*x -> tmp
    # For each i in [0, n):
    #   tmp[i] = dot(A[i*n..], x[0..n-1])

    movq    %r10, %rcx      # outer loop count
    xorq    %rax, %rax      # i = 0

.Louter_A:
    # Compute dot product for row i
    # Row i of A: A + i*n*8
    # x: r14
    # Result: tmp + i*8

    # Compute base of row i in A
    # offset = i * n * 8
    # Use mul
    movq    %r10, %rdx
    imulq   %rax, %rdx      # rdx = i * n
    salq    $3, %rdx        # rdx = i * n * 8
    leaq    (%r11, %rdx), %rsi   # rsi = A + i*n*8

    # Dot product of rsi (A row) and r14 (x) for n elements
    # Initialize accumulator
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1

    movq    %r10, %rdx      # j = n
    leaq    (%rsi, %r14, 0), %rdx  # wait, I need separate pointers

    # Let me use:
    # %rdx = pointer to current element in A row
    # %r8  = pointer to current element in x  -- no, r8 is tmp
    # Let me use different regs

    # Restart inner loop computation
    movq    %rsi, %rbx      # rbx = ptr to A[i*n + j], j=0
    movq    %r14, %r8       # r8 = ptr to x[j] (temporarily override, will restore)

    movq    %r10, %rdx      # j = n, counting down

.Linner_A:
    # Load A element and x element, multiply, add
    movsd   (%rbx), %xmm2
    movsd   (%r8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    # Unroll a bit more? Let's do 2 at a time for efficiency
    # Actually, let me just do the simple version first, then optimize

    addq    $8, %rbx
    addq    $8, %r8
    decq    %rdx
    jne     .Linner_A

    # Sum xmm0 and xmm1
    addsd   %xmm1, %xmm0

    # Store to tmp[i]
    # tmp + i*8
    movq    %r10, %rdx
    imulq   %rax, %rdx
    salq    $3, %rdx
    movsd   %xmm0, (%r13, %rdx)

    # Next row
    incq    %rax
    loop    .Louter_A

    # Now compute B*x
    # Similar, but accumulate into y (or a separate buffer, then combine)
    # Actually, let me compute B*x into a temp area, or directly into y with beta scaling,
    # then add alpha * A*x.
    #
    # Let me compute B*x into tmp again (overwrite), then:
    # y[i] = alpha * (A*x)[i] + beta * (B*x)[i]
    # But I overwrote tmp. Let me save A*x results somewhere.
    #
    # Better approach: compute A*x into tmp. Then compute B*x and for each element,
    # compute y[i] = alpha*tmp[i] + beta*(B*x element).
    #
    # But I need tmp[i] to still be available. Since I'm computing B*x row by row,
    # I can for row i: compute Bx_i = dot(B row i, x), then y[i] = alpha*tmp[i] + beta*Bx_i.

    # Let me restructure: compute A*x into tmp first (done above).
    # Then for each i: compute Bx_i = dot(B[i*n..], x), y[i] = alpha*tmp[i] + beta*Bx_i.

    # But I already used the structure above. Let me redo more carefully.

    # Actually, the above code already computed A*x into tmp. Good.
    # Now compute for each i: y[i] = alpha*tmp[i] + beta*dot(B row i, x)

    movq    %r10, %rcx      # outer loop count again
    xorq    %rax, %rax      # i = 0

.Louter_B:
    # Compute dot product of row i of B with x
    movq    %r10, %rdx
    imulq   %rax, %rdx
    salq    $3, %rdx
    leaq    (%r12, %rdx), %rsi   # rsi = B + i*n*8

    # Dot product
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1

    movq    %rsi, %rbx
    movq    %r14, %r8

    movq    %r10, %rdx

.Linner_B:
    movsd   (%rbx), %xmm2
    movsd   (%r8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    addq    $8, %rbx
    addq    $8, %r8
    decq    %rdx
    jne     .Linner_B

    addsd   %xmm1, %xmm0

    # Now: y[i] = alpha * tmp[i] + beta * Bx_i
    # Load alpha, beta, tmp[i], and Bx_i (=xmm0)
    movsd   96(%rsp), %xmm1    # alpha
    movsd   104(%rsp), %xmm3   # beta
    movq    %r10, %rdx
    imulq   %rax, %rdx
    salq    $3, %rdx
    movsd   (%r13, %rdx), %xmm2  # tmp[i] = (A*x)[i]

    # y[i] = alpha*tmp[i] + beta*Bx_i
    mulsd   %xmm1, %xmm2       # alpha * tmp[i]
    mulsd   %xmm3, %xmm0       # beta * Bx_i
    addsd   %xmm0, %xmm2       # sum

    movsd   %xmm2, (%r15, %rdx)  # store to y[i]

    incq    %rax
    loop    .Louter_B

.Lcleanup:
    addq    $16, %rsp
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.size gesummv, .-gesummv
