    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r15        # n
    movsd   %xmm0, %xmm6      # alpha
    movsd   %xmm1, %xmm7      # beta

    movq    16(%rbp), %r10    # u2
    movq    24(%rbp), %r11    # v2
    movq    32(%rbp), %r12    # w
    movq    40(%rbp), %r13    # x
    movq    48(%rbp), %r14    # y
    movq    56(%rbp), %rbx    # z

    # ---- Step 1: A = A + u1*v1^T + u2*v2^T ----
    xorq    %rax, %rax        # i = 0
.L1_outer:
    xorq    %rdx, %rdx        # j = 0
    movsd   (%r8,%rax,8), %xmm0   # u1[i]
    movsd   (%r10,%rax,8), %xmm2  # u2[i]
    # compute i*n for offset
    movq    %rax, %rcx
    imulq   %r15, %rcx
    shlq    $3, %rcx          # *8 for double
    leaq    (%rcx,%rcx), %rcx # placeholder - better: use imul directly
    # Better: compute index = (i*n + j)*8 in one go
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %rdx, %rcx
    leaq    (,%rcx,8), %rcx   # offset in bytes
.L1_inner:
    movsd   (%r9,%rdx,8), %xmm1   # v1[j]
    mulsd   %xmm1, %xmm0          # u1[i]*v1[j]
    movsd   (%r11,%rdx,8), %xmm3  # v2[j]
    mulsd   %xmm3, %xmm2          # u2[i]*v2[j]
    addsd   %xmm2, %xmm0          # sum
    # A[i*n+j] += sum
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %rdx, %rcx
    leaq    (,%rcx,8), %rcx       # byte offset
    addq    %rcx, %rcx??   # No, use base address
    # Actually: A + i*n*8 + j*8
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %rdx, %rcx
    movsd   (%rcx, %rax,0)?? — this is wrong.

    # I'll write clean code now properly.

    # Proper indexing:
    movq    %rax, %rcx           # i
    imulq   %r15, %rcx           # i*n
    addq    %rdx, %rcx           # i*n+j
    leaq    (,%rcx,8), %rcx      # byte offset
    addq    %rcx, %rcx1?  -- fixed:

    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %rdx, %rcx
    movsd   (%rcx,%rcx,8???)

    # Better - use address arithmetic properly:

    # (i*n + j) * 8 = offset
    # Base A is in %rcx at start, but we've overwritten rcx. Save it.
    # We'll keep A in a call-saved register.

    pushq   %rdi   # save n? Already in r15.
    movq    %rcx, %rbp? No – rbp is frame pointer.

    # Let me just write clean code with a saved A pointer.

    # Actually to avoid complexity, I'll use a different register for A.
    # Save A in rsi? No, that's used. We'll use rbx? Already used for z.

    # Let's restructure. Save pointers we need:
    # A: can keep in rsi? Not safe. Use stack.

    # Since we have many args, I'll save them all on stack.

    # New approach – save all relevant pointers at start.

    pushq   %r12          # already saved
    pushq   %r13          # already saved
    # We'll use stack for temp: A at -8(%rbp), etc.

    # This is getting messy. Let me write the full clean solution:

    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r15        # n
    movsd   %xmm0, %xmm6      # alpha
    movsd   %xmm1, %xmm7      # beta

    movq    %rcx, %r12        # A (save in r12)
    movq    %r8, %r8          # u1 (non-volatile? We'll keep)
    movq    %r9, %r9          # v1
    movq    16(%rbp), %r10    # u2
    movq    24(%rbp), %r11    # v2
    movq    32(%rbp), %r13    # w
    movq    40(%rbp), %rbx    # x
    movq    48(%rbp), %r14    # y
    movq    56(%rbp), %rbp?  # careful – don't lose frame pointer.

    # Better – use caller-saved registers for vectors.
    # Let's store pointers on stack:
    subq    $64, %rsp
    movq    %r8, -8(%rbp)     # u1
    movq    %r9, -16(%rbp)    # v1
    movq    %r10, -24(%rbp)   # u2
    movq    %r11, -32(%rbp)   # v2
    movq    32(%rbp), %rax
    movq    %rax, -40(%rbp)   # w
    movq    40(%rbp), %rax
    movq    %rax, -48(%rbp)   # x
    movq    48(%rbp), %rax
    movq    %rax, -56(%rbp)   # y
    movq    56(%rbp), %rax
    movq    %rax, -64(%rbp)   # z

    movq    %rcx, %r12        # A

    # ---- Step 1: A = A + u1*v1^T + u2*v2^T ----
    xorq    %rax, %rax        # i = 0
.L1_outer:
    movq    -8(%rbp), %r8     # u1
    movq    -16(%rbp), %r9    # v1
    movq    -24(%rbp), %r10   # u2
    movq    -32(%rbp), %r11   # v2
    movsd   (%r8,%rax,8), %xmm0   # u1[i]
    movsd   (%r10,%rax,8), %xmm2  # u2[i]
    xorq    %rdx, %rdx        # j = 0
.L1_inner:
    movsd   (%r9,%rdx,8), %xmm1   # v1[j]
    mulsd   %xmm1, %xmm0          # u1[i]*v1[j]
    movsd   (%r11,%rdx,8), %xmm3  # v2[j]
    mulsd   %xmm3, %xmm2          # u2[i]*v2[j]
    addsd   %xmm2, %xmm0          # sum
    # compute A[i*n+j]
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %rdx, %rcx
    leaq    (,%rcx,8), %rcx       # byte offset
    addq    %r12, %rcx           # address
    movsd   (%rcx), %xmm4
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%rcx)
    incq    %rdx
    cmpq    %r15, %rdx
    jne     .L1_inner
    incq    %rax
    cmpq    %r15, %rax
    jne     .L1_outer

    # ---- Step 2: x = x + beta * (A^T y) + z ----
    xorq    %rax, %rax        # i = 0
.L2_outer:
    xorpd   %xmm0, %xmm0      # sum = 0
    xorq    %rdx, %rdx        # j = 0
.L2_inner:
    # A^T y: element (i,j) = A[j*n + i] * y[j]
    movq    %rdx, %rcx
    imulq   %r15, %rcx
    addq    %rax, %rcx
    leaq    (,%rcx,8), %rcx
    addq    %r12, %rcx       # &A[j*n+i]
    movsd   (%rcx), %xmm1
    movq    -56(%rbp), %r14  # y
    movsd   (%r14,%rdx,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdx
    cmpq    %r15, %rdx
    jne     .L2_inner
    mulsd   %xmm7, %xmm0      # beta * sum
    movq    -64(%rbp), %rbx  # z
    movsd   (%rbx,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movq    -48(%rbp), %rcx  # x
    movsd   (%rcx,%rax,8), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rcx,%rax,8)
    incq    %rax
    cmpq    %r15, %rax
    jne     .L2_outer

    # ---- Step 3: w = w + alpha * A x ----
    xorq    %rax, %rax        # i = 0
.L3_outer:
    xorpd   %xmm0, %xmm0      # sum = 0
    xorq    %rdx, %rdx        # j = 0
.L3_inner:
    # A x: element (i,j) = A[i*n+j] * x[j]
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %rdx, %rcx
    leaq    (,%rcx,8), %rcx
    addq    %r12, %rcx       # &A[i*n+j]
    movsd   (%rcx), %xmm1
    movq    -48(%rbp), %r13  # x
    movsd   (%r13,%rdx,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rdx
    cmpq    %r15, %rdx
    jne     .L3_inner
    mulsd   %xmm6, %xmm0      # alpha * sum
    movq    -40(%rbp), %r13  # w
    movsd   (%r13,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13,%rax,8)
    incq    %rax
    cmpq    %r15, %rax
    jne     .L3_outer

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemver, .-gemver
