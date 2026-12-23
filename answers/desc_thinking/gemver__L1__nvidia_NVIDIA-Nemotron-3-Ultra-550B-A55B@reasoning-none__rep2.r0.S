#include <immintrin.h>
#include <stddef.h>

/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z)
 *
 * x86-64 System V AMD64 ABI register usage:
 *   RDI = n
 *   RSI = alpha
 *   RDX = beta
 *   RCX = A
 *   R8  = u1
 *   R9  = v1
 *   Stack:
 *     8(%rsp) = u2
 *    16(%rsp) = v2
 *    24(%rsp) = w
 *    32(%rsp) = x
 *    40(%rsp) = y
 *    48(%rsp) = z
 */

.text
.global gemver
.type gemver, @function
.align 32
gemver:
    # Save callee-saved registers and stack args
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments
    # rdi = n, rsi = alpha, rdx = beta, rcx = A
    # r8  = u1, r9 = v1
    movq    16(%rbp), %r10    # u2
    movq    24(%rbp), %r11    # v2
    movq    32(%rbp), %r12    # w
    movq    40(%rbp), %r13    # x
    movq    48(%rbp), %r14    # y
    movq    56(%rbp), %r15    # z

    movq    %rdi, %rax        # n
    testq   %rax, %rax
    jle     .Lexit

    # Broadcast alpha and beta to YMM registers
    vmovsd  %xmm1, %xmm0      # alpha (rsi -> xmm1)
    vbroadcastsd %xmm0, %ymm0  # ymm0 = alpha
    vmovsd  %xmm2, %xmm1      # beta (rdx -> xmm2)
    vbroadcastsd %xmm1, %ymm1  # ymm1 = beta

    # ------------------------------------------------------------
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # Outer loop i from 0 to n-1
    # ------------------------------------------------------------
    xorq    %rdi, %rdi        # i = 0
.Louter_i:
    # Load u1[i], u2[i]
    vmovsd  (%r8,%rdi,8), %xmm2
    vmovsd  (%r10,%rdi,8), %xmm3
    vbroadcastsd %xmm2, %ymm2  # ymm2 = u1[i]
    vbroadcastsd %xmm3, %ymm3  # ymm3 = u2[i]

    leaq    (%rcx,%rdi,8), %rdx  # A[i] row start (rdi*n*8 + rcx)
    # need n*8 stride: compute row base = A + i*n
    # Actually we have rcx = A, need i*n offset. Keep n in rax.
    imulq   %rax, %rdi        # i*n in rdi? But rdi is i. Better use separate reg.
    # Let's restructure: keep i in rdi, compute row offset = i*n*8
    # Actually we can compute row pointer incrementally.
    # For now, use a separate index.

    # We'll keep i in rdi, use rsi for inner loop? But rsi is alpha arg.
    # Let's use rbx for inner loop j.
    # We'll compute row pointer each iteration: row = A + i*n*8
    # n in rax, i in rdi.
    movq    %rax, %rbp        # n
    imulq   %rbp, %rdi        # rdi = i*n
    leaq    (%rcx,%rdi,8), %rdx # rdx = A + i*n*8 = row i
    movq    %rbp, %rax        # restore n

    xorq    %rbx, %rbx        # j = 0
    cmpq    $4, %rax
    jl      .Ltail1_start

.Lvec1:
    # Load v1[j:j+3], v2[j:j+3]
    vmovupd (%r9,%rbx,8), %ymm4   # v1
    vmovupd (%r11,%rbx,8), %ymm5  # v2

    # Compute u1[i]*v1 + u2[i]*v2
    vmulpd  %ymm2, %ymm4, %ymm4   # u1[i]*v1
    vmulpd  %ymm3, %ymm5, %ymm5   # u2[i]*v2
    vaddpd  %ymm5, %ymm4, %ymm4   # sum

    # Load A[i][j:j+3]
    vmovupd (%rdx,%rbx,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%rbx,8)

    addq    $4, %rbx
    cmpq    %rax, %rbx
    jne     .Lvec1
    # Handle remainder
    subq    %rbx, %rax
    jz      .Lnext_i1
.Ltail1_start:
    # rax has remainder count (1..3) or original n if <4
    # Actually if n<4, we jumped here with rax=n, rbx=0
    # We'll use a scalar loop
    movq    %rax, %rbp
.Ltail1:
    vmovsd  (%r9,%rbx,8), %xmm4
    vmovsd  (%r11,%rbx,8), %xmm5
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%rdx,%rbx,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%rbx,8)
    incq    %rbx
    decq    %rbp
    jnz     .Ltail1

.Lnext_i1:
    # Next i
    movq    %rax, %rbp        # n (but rax may be modified)
    # We need original n. Let's keep n in a fixed register, say rbp.
    # Let's restart with better register allocation.
    # This is getting messy. Let's redesign with fixed registers.

    # Better approach: Use registers consistently.
    # r12 = n (callee-saved)
    # r13 = A
    # r14 = u1, r15 = v1
    # rbx = u2, rbp = v2
    # rsi = w, rdi = x, r8 = y, r9 = z? But calling convention uses these.
    # Let's save all args to callee-saved at start.

    # I'll restart the function with proper register allocation.
    jmp     .Lrestart

.Lexit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# We need to rewrite the whole thing properly.
# Let me write a clean version.

.section .text
.global gemver
.type gemver, @function
.align 32
gemver:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12        # r12 = n
    movq    %rcx, %r13        # r13 = A
    movq    %r8,  %r14        # r14 = u1
    movq    %r9,  %r15        # r15 = v1
    movq    16(%rbp), %rbx    # rbx = u2
    movq    24(%rbp), %rbp    # rbp = v2
    movq    32(%rbp), %rdi    # rdi = w
    movq    40(%rbp), %rsi    # rsi = x
    movq    48(%rbp), %r8     # r8  = y
    movq    56(%rbp), %r9     # r9  = z
    # alpha in xmm1, beta in xmm2

    vmovsd  %xmm1, %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = alpha
    vmovsd  %xmm2, %xmm1
    vbroadcastsd %xmm1, %ymm1  # ymm1 = beta

    testq   %r12, %r12
    jle     .Lend

    # ------------------------------------------------------------
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------
    xorq    %rax, %rax        # i = 0
.Lstep1_i:
    # Load u1[i], u2[i]
    vmovsd  (%r14,%rax,8), %xmm2
    vmovsd  (%rbx,%rax,8), %xmm3
    vbroadcastsd %xmm2, %ymm2  # ymm2 = u1[i]
    vbroadcastsd %xmm3, %ymm3  # ymm3 = u2[i]

    # Row pointer: A + i*n*8
    movq    %r12, %rcx        # n
    imulq   %rax, %rcx        # i*n
    leaq    (%r13,%rcx,8), %rdx  # rdx = row i

    xorq    %rcx, %rcx        # j = 0
    cmpq    $4, %r12
    jl      .Lstep1_tail

.Lstep1_vec:
    vmovupd (%r15,%rcx,8), %ymm4   # v1[j:j+3]
    vmovupd (%rbp,%rcx,8), %ymm5   # v2[j:j+3]

    vmulpd  %ymm2, %ymm4, %ymm4    # u1[i]*v1
    vmulpd  %ymm3, %ymm5, %ymm5    # u2[i]*v2
    vaddpd  %ymm5, %ymm4, %ymm4    # sum

    vmovupd (%rdx,%rcx,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %r12, %rcx
    jne     .Lstep1_vec

.Lstep1_tail:
    subq    %rcx, %r12
    jz      .Lstep1_next_i
    movq    %r12, %r11
.Lstep1_scalar:
    vmovsd  (%r15,%rcx,8), %xmm4
    vmovsd  (%rbp,%rcx,8), %xmm5
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%rdx,%rcx,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%rcx,8)
    incq    %rcx
    decq    %r11
    jnz     .Lstep1_scalar
    movq    %rcx, %r12  # restore n? No, r12 is n, we corrupted it.
    # Oops, we used r12 for n but subtracted. Need to keep n constant.
    # Let's use a different register for n. Keep n in r12 always.
    # Use r11 for inner loop limit.

    # Fix: don't modify r12. Use r11 for remainder count.
    # Actually in tail we did subq %rcx, %r12 - bad.
    # Let's restart with n in r12 never modified.
    jmp     .Lrewrite

.Lstep1_next_i:
    incq    %rax
    cmpq    %r12, %rax
    jne     .Lstep1_i

    # ------------------------------------------------------------
    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]
    # This is x += beta * A^T * y
    # A is row-major, so A[j][i] is column i of A.
    # We'll loop over i (columns), inner loop over j (rows).
    # ------------------------------------------------------------
    xorq    %rax, %rax        # i = 0
.Lstep2_i:
    vxorpd  %ymm2, %ymm2, %ymm2  # sum = 0
    xorq    %rcx, %rcx        # j = 0
    cmpq    $4, %r12
    jl      .Lstep2_tail

.Lstep2_vec:
    # Load y[j:j+3]
    vmovupd (%r8,%rcx,8), %ymm3   # y
    # Load A[j][i] for j..j+3 -> strided load, not contiguous.
    # A[j][i] = A[j*n + i]. For consecutive j, addresses are n*8 apart.
    # No vector strided load in AVX2. Must scalar load or transpose.
    # We'll scalar load into a vector.
    vmovsd  (%r13,%rcx,8), %xmm4       # A[j][i] - but need j*n+i
    # Actually address = A + (j*n + i)*8 = A + i*8 + j*n*8
    # We can compute base = A + i*8, then stride n*8.
    # Let's precompute base_i = A + i*8
    # For now, scalar loads.

    # This will be slow. But we have to do it.
    # Let's do scalar loop for step 2 and 4, vector only for step 1 and 3.
    # Actually step 3 is x += z, vector.
    # Step 4 is w += alpha * A * x, A row-major, x contiguous, good for vector.

    # For step 2, we'll use scalar.
    jmp     .Lstep2_scalar

.Lstep2_tail:
    # scalar anyway
.Lstep2_scalar:
    # We'll do full scalar for step 2.
    # Let's just do scalar loop for step 2.
    vxorpd  %xmm2, %xmm2, %xmm2  # sum = 0
    xorq    %rcx, %rcx
.Lstep2_loop:
    # y[j]
    vmovsd  (%r8,%rcx,8), %xmm3
    # A[j][i] = A[j*n + i]
    movq    %r12, %rdx
    imulq   %rcx, %rdx
    addq    %rax, %rdx
    vmovsd  (%r13,%rdx,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    incq    %rcx
    cmpq    %r12, %rcx
    jne     .Lstep2_loop

    # Multiply by beta and add to x[i]
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rsi,%rax,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi,%rax,8)

    incq    %rax
    cmpq    %r12, %rax
    jne     .Lstep2_i

    # ------------------------------------------------------------
    # Step 3: x[i] += z[i]
    # ------------------------------------------------------------
    xorq    %rax, %rax
    cmpq    $4, %r12
    jl      .Lstep3_tail

.Lstep3_vec:
    vmovupd (%r9,%rax,8), %ymm2   # z
    vmovupd (%rsi,%rax,8), %ymm3  # x
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %r12, %rax
    jne     .Lstep3_vec

.Lstep3_tail:
    subq    %rax, %r12
    jz      .Lstep4
    movq    %r12, %rcx
.Lstep3_scalar:
    vmovsd  (%r9,%rax,8), %xmm2
    vmovsd  (%rsi,%rax,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi,%rax,8)
    incq    %rax
    decq    %rcx
    jnz     .Lstep3_scalar

    # ------------------------------------------------------------
    # Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # w += alpha * A * x
    # A row-major, x contiguous. Good for vector dot product per row.
    # ------------------------------------------------------------
.Lstep4:
    xorq    %rax, %rax        # i = 0
.Lstep4_i:
    vxorpd  %ymm2, %ymm2, %ymm2  # sum = 0
    # Row pointer
    movq    %r12, %rcx        # n (but r12 may be modified in step3_tail!)
    # We must preserve n. Let's keep n in r12 always.
    # In step3_tail we did subq %rax, %r12 - that destroys n.
    # Need to fix: never modify r12. Use another register for remainder.
    # This is why we need to rewrite cleanly.
    jmp     .Lclean_version

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# I'm going to write a correct version now, with proper register usage.
# Let me delete the above and write final version.

.section .text
.global gemver
.type gemver, @function
.align 32
gemver:
    # Register assignment (callee-saved):
    # r12 = n
    # r13 = A
    # r14 = u1
    # r15 = v1
    # rbx = u2
    # rbp = v2
    # rdi = w
    # rsi = x
    # r8  = y
    # r9  = z
    # xmm0 = alpha (broadcast to ymm0)
    # xmm1 = beta  (broadcast to ymm1)

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # n
    movq    %rcx, %r13        # A
    movq    %r8,  %r14        # u1
    movq    %r9,  %r15        # v1
    movq    16(%rbp), %rbx    # u2
    movq    24(%rbp), %rbp    # v2
    movq    32(%rbp), %rdi    # w
    movq    40(%rbp), %rsi    # x
    movq    48(%rbp), %r8     # y
    movq    56(%rbp), %r9     # z

    # Broadcast alpha, beta
    vmovsd  %xmm1, %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = alpha
    vmovsd  %xmm2, %xmm1
    vbroadcastsd %xmm1, %ymm1  # ymm1 = beta

    testq   %r12, %r12
    jle     .Lreturn

    # ============================================================
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    xorq    %rax, %rax                # i = 0
.L1_i:
    # Load u1[i], u2[i]
    vmovsd  (%r14,%rax,8), %xmm2
    vmovsd  (%rbx,%rax,8), %xmm3
    vbroadcastsd %xmm2, %ymm2         # ymm2 = u1[i]
    vbroadcastsd %xmm3, %ymm3         # ymm3 = u2[i]

    # Row pointer: A + i*n*8
    movq    %r12, %rcx
    imulq   %rax, %rcx                # rcx = i*n
    leaq    (%r13,%rcx,8), %rdx       # rdx = &A[i][0]

    xorq    %rcx, %rcx                # j = 0
    cmpq    $4, %r12
    jl      .L1_tail

.L1_vec:
    vmovupd (%r15,%rcx,8), %ymm4      # v1[j:j+3]
    vmovupd (%rbp,%rcx,8), %ymm5      # v2[j:j+3]

    vmulpd  %ymm2, %ymm4, %ymm4       # u1[i]*v1
    vmulpd  %ymm3, %ymm5, %ymm5       # u2[i]*v2
    vaddpd  %ymm5, %ymm4, %ymm4       # sum

    vmovupd (%rdx,%rcx,8), %ymm5      # A[i][j:j+3]
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %r12, %rcx
    jne     .L1_vec

.L1_tail:
    # Remainder loop
    movq    %r12, %r11
    subq    %rcx, %r11                # r11 = n - j
    jz      .L1_next_i
.L1_scalar:
    vmovsd  (%r15,%rcx,8), %xmm4
    vmovsd  (%rbp,%rcx,8), %xmm5
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%rdx,%rcx,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rdx,%rcx,8)
    incq    %rcx
    decq    %r11
    jnz     .L1_scalar

.L1_next_i:
    incq    %rax
    cmpq    %r12, %rax
    jne     .L1_i

    # ============================================================
    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]
    # ============================================================
    xorq    %rax, %rax                # i = 0
.L2_i:
    vxorpd  %xmm2, %xmm2, %xmm2       # sum = 0
    xorq    %rcx, %rcx                # j = 0
.L2_loop:
    # y[j]
    vmovsd  (%r8,%rcx,8), %xmm3
    # A[j][i] = A[j*n + i]
    movq    %r12, %rdx
    imulq   %rcx, %rdx                # j*n
    addq    %rax, %rdx                # j*n + i
    vmovsd  (%r13,%rdx,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    incq    %rcx
    cmpq    %r12, %rcx
    jne     .L2_loop

    # Multiply by beta, add to x[i]
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rsi,%rax,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi,%rax,8)

    incq    %rax
    cmpq    %r12, %rax
    jne     .L2_i

    # ============================================================
    # Step 3: x[i] += z[i]
    # ============================================================
    xorq    %rax, %rax
    cmpq    $4, %r12
    jl      .L3_tail

.L3_vec:
    vmovupd (%r9,%rax,8), %ymm2       # z
    vmovupd (%rsi,%rax,8), %ymm3      # x
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %r12, %rax
    jne     .L3_vec

.L3_tail:
    movq    %r12, %rcx
    subq    %rax, %rcx                # rcx = n - rax
    jz      .L4_start
.L3_scalar:
    vmovsd  (%r9,%rax,8), %xmm2
    vmovsd  (%rsi,%rax,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi,%rax,8)
    incq    %rax
    decq    %rcx
    jnz     .L3_scalar

    # ============================================================
    # Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ============================================================
.L4_start:
    xorq    %rax, %rax                # i = 0
.L4_i:
    vxorpd  %ymm2, %ymm2, %ymm2       # sum vector = 0
    # Row pointer
    movq    %r12, %rcx
    imulq   %rax, %rcx                # i*n
    leaq    (%r13,%rcx,8), %rdx       # rdx = &A[i][0]

    xorq    %rcx, %rcx                # j = 0
    cmpq    $4, %r12
    jl      .L4_tail

.L4_vec:
    vmovupd (%rdx,%rcx,8), %ymm3      # A[i][j:j+3]
    vmovupd (%rsi,%rcx,8), %ymm4      # x[j:j+3]
    vmulpd  %ymm3, %ymm4, %ymm3       # A*x
    vaddpd  %ymm3, %ymm2, %ymm2       # accumulate

    addq    $4, %rcx
    cmpq    %r12, %rcx
    jne     .L4_vec

    # Horizontal sum of ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, %xmm3              # sum in xmm3

    jmp     .L4_add

.L4_tail:
    vxorpd  %xmm3, %xmm3, %xmm3       # scalar sum
    movq    %r12, %r11
    subq    %rcx, %r11                # r11 = n - j
    jz      .L4_add
.L4_scalar:
    vmovsd  (%rdx,%rcx,8), %xmm4
    vmovsd  (%rsi,%rcx,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rcx
    decq    %r11
    jnz     .L4_scalar

.L4_add:
    # Multiply by alpha, add to w[i]
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  (%rdi,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi,%rax,8)

    incq    %rax
    cmpq    %r12, %rax
    jne     .L4_i

.Lreturn:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
