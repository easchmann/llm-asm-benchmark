.text
.global gesummv
.type gesummv, @function

gesummv:
    # Register mapping (System V AMD64 ABI):
    # RDI  = n
    # RSI  = alpha (double)
    # RDX  = beta  (double)
    # RCX  = A
    # R8   = B
    # R9   = tmp
    # [RSP+8]  = x
    # [RSP+16] = y

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx        # rbx = n
    movsd   %xmm1, 8(%rsp)    # spill alpha
    movsd   %xmm2, 16(%rsp)   # spill beta
    movq    %rcx, %r12        # r12 = A
    movq    %r8, %r13         # r13 = B
    movq    %r9, %r14         # r14 = tmp
    movq    16(%rbp), %r15    # r15 = x
    movq    24(%rbp), %rdi    # rdi = y (output)

    testq   %rbx, %rbx
    jle     .Lend             # n >= 1 per spec, but be safe

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd 8(%rsp), %ymm4   # ymm4 = alpha
    vbroadcastsd 16(%rsp), %ymm5  # ymm5 = beta

    xorl    %eax, %eax        # i = 0
.Louter:
    # Compute dot product for row i of A and B with vector x
    vxorpd  %ymm0, %ymm0, %ymm0   # sum_a = 0
    vxorpd  %ymm1, %ymm1, %ymm1   # sum_b = 0

    movq    %rbx, %rcx        # rcx = n (remaining elements)
    leaq    (%r12,%rax,8), %rsi   # rsi = &A[i*n]
    leaq    (%r13,%rax,8), %rdx   # rdx = &B[i*n]

    # Vectorized loop (4 doubles per iteration)
.Linner_vec:
    cmpq    $4, %rcx
    jb      .Linner_scalar

    vmovupd (%r15), %ymm2           # load x[j..j+3]
    vmovupd (%rsi), %ymm3           # load A[i][j..j+3]
    vfmadd231pd %ymm3, %ymm2, %ymm0 # sum_a += A * x
    vmovupd (%rdx), %ymm3           # load B[i][j..j+3]
    vfmadd231pd %ymm3, %ymm2, %ymm1 # sum_b += B * x

    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %r15
    subq    $4, %rcx
    jmp     .Linner_vec

.Linner_scalar:
    testq   %rcx, %rcx
    je      .Lhorizontal

    # Scalar remainder loop
    vmovsd  (%r15), %xmm2
    vmovsd  (%rsi), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm0
    vmovsd  (%rdx), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm1

    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %r15
    decq    %rcx
    jne     .Linner_scalar

.Lhorizontal:
    # Horizontal sum of ymm0 -> xmm0 (sum_a)
    # Horizontal sum of ymm1 -> xmm1 (sum_b)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd       %xmm2, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm2
    vaddpd       %xmm2, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1

    # y[i] = alpha * sum_a + beta * sum_b
    vmulsd  8(%rsp), %xmm0, %xmm0     # xmm0 = alpha * sum_a
    vmulsd  16(%rsp), %xmm1, %xmm1    # xmm1 = beta * sum_b
    vaddsd  %xmm1, %xmm0, %xmm0       # xmm0 = result
    vmovsd  %xmm0, (%rdi)             # store y[i]

    # Store tmp[i] = sum_a (original sum_a is lost in xmm0, but we don't need it after this)
    # Wait, we need tmp[i] = sum of A[i][j]*x[j]. We computed that in sum_a.
    # But we overwrote xmm0 with alpha*sum_a. We need to store sum_a to tmp.
    # We can extract sum_a before the multiplication.
    # Let's fix: after horizontal sum, sum_a is in xmm0, sum_b in xmm1.
    # Store sum_a to tmp[i] FIRST.
    # Then compute y[i].

    # Re-doing the end logic:
    # After .Lhorizontal:
    # xmm0 = sum_a, xmm1 = sum_b
    vmovsd  %xmm0, (%r14,%rax,8)      # tmp[i] = sum_a
    vmulsd  8(%rsp), %xmm0, %xmm0     # alpha * sum_a
    vmulsd  16(%rsp), %xmm1, %xmm1    # beta * sum_b
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)             # y[i] = result

    # Next row
    incq    %rax
    cmpq    %rax, %rbx
    jne     .Louter

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gesummv, .-gesummv
