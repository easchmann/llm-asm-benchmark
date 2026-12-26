    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A (n x m, row-major)
    # rcx = s (output, length m)
    # r8  = q (output, length n)
    # r9  = p (input, length n)  -- corrected to match signature (p is length n)
    # 8(%rsp) = r (input, length m)  -- wait, let's double-check the signature.

    # Actually the signature is: 
    # void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
    # So:
    # m: rdi, n: rsi, A: rdx, s: rcx, q: r8, p: r9, r: stack at 8(%rsp)

    # Load r into r10
    movq 8(%rsp), %r10   # r pointer

    # We need to compute:
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]

    # We'll use a simple scalar loop with SSE2 for double arithmetic.
    # Variables:
    # r11 = i (row index)
    # r12 = j (column index)
    # r13 = pointer to A row offset

    # ---- Compute s (transpose multiply) ----
    # s[j] = A[0*m+j]*r[0] + A[1*m+j]*r[1] + ... for i=0..n-1
    xor  %r12, %r12       # j = 0
.Ls_loop_j:
    xorpd %xmm0, %xmm0    # sum = 0.0
    xor  %r11, %r11       # i = 0
    # point to A + i*m + j (start with i=0)
    movq %rdx, %r13       # base A
.Ls_loop_i:
    # Load A[i*m + j] into xmm1
    movsd (%r13, %r11, 8), %xmm1  # but that's wrong: index needs scaling by m
    # We need address = A + i*m + j. Better to compute address.
    # Instead, we'll index with base+offset: A + i*m*8 + j*8.
    # For each i, we'll recompute using imul.

    # Let's do: temp = i*m*8 + j*8
    movq %r11, %rax       # i
    imulq %rdi, %rax      # i*m
    imulq $8, %rax        # i*m*8
    addq %r12, %rax       # + j
    # Now rax is byte offset.
    movsd (%rdx, %rax), %xmm1   # A[i*m+j]
    # Load r[i]
    movsd (%r10, %r11, 8), %xmm2 # r[i]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r11
    cmpq %rsi, %r11
    jl   .Ls_loop_i
    # store s[j]
    movsd %xmm0, (%rcx, %r12, 8)
    incq %r12
    cmpq %rdi, %r12
    jl   .Ls_loop_j

    # ---- Compute q (normal multiply) ----
    # q[i] = sum_{j=0}^{m-1} A[i*m+j] * p[j]
    xor  %r11, %r11       # i = 0
.Lq_loop_i:
    xorpd %xmm0, %xmm0    # sum = 0.0
    xor  %r12, %r12       # j = 0
.Lq_loop_j:
    # Address = A + i*m*8 + j*8
    movq %r11, %rax
    imulq %rdi, %rax
    imulq $8, %rax
    addq %r12, %rax
    movsd (%rdx, %rax), %xmm1   # A[i*m+j]
    movsd (%r9, %r12, 8), %xmm2 # p[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %r12
    cmpq %rdi, %r12
    jl   .Lq_loop_j
    movsd %xmm0, (%r8, %r11, 8)
    incq %r11
    cmpq %rsi, %r11
    jl   .Lq_loop_i

    ret
    .size bicg, .-bicg
