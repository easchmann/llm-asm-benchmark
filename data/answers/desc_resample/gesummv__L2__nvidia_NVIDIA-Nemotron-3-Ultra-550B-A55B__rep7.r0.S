.section .text
.global gesummv
.type gesummv, @function
gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp (unused), r8 = x, r9 = y

    movq    %rdi, %r10            # r10 = n (outer loop counter)
    movq    %rsi, %r11            # r11 = A_ptr (current element in A)
    movq    %rdx, %rsi            # rsi = B_ptr (current element in B)
    movq    %r8,  %rdx            # rdx = x_base (constant)
    movq    %r9,  %r8             # r8  = y_ptr (current output)

    vbroadcastsd %xmm0, %ymm0     # ymm0 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm1     # ymm1 = [beta,  beta,  beta,  beta]

    testq   %r10, %r10
    jz      .Lend

.Louter:
    movq    %rdx, %rdi            # rdi = x_ptr (reset to start of x for each row)

    vxorpd  %ymm2, %ymm2, %ymm2   # accumulator for alpha*A*x
    vxorpd  %ymm3, %ymm3, %ymm3   # accumulator for beta*B*x

    movq    %r10, %rax
    shrq    $2, %rax              # rax = n / 4 (vector iterations)
    testq   %rax, %rax
    jz      .Lafter_vector

.Lvector:
    vmovupd (%rdi), %ymm6         # load 4 x values
    vmovupd (%r11), %ymm4         # load 4 A values
    vmovupd (%rsi), %ymm5         # load 4 B values

    vmulpd  %ymm0, %ymm4, %ymm4   # A * alpha
    vmulpd  %ymm1, %ymm5, %ymm5   # B * beta

    vfmadd231pd %ymm6, %ymm4, %ymm2   # ymm2 += ymm4 * ymm6
    vfmadd231pd %ymm6, %ymm5, %ymm3   # ymm3 += ymm5 * ymm6

    addq    $32, %rdi
    addq    $32, %r11
    addq    $32, %rsi
    decq    %rax
    jnz     .Lvector

.Lafter_vector:
    # Horizontal sum of ymm2 (alpha*A*x) into xmm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd       %xmm4, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2

    # Horizontal sum of ymm3 (beta*B*x) into xmm3
    vextractf128 $1, %ymm3, %xmm4
    vaddpd       %xmm4, %xmm3, %xmm3
    vhaddpd      %xmm3, %xmm3, %xmm3

    # Combine the two partial sums
    vaddsd  %xmm3, %xmm2, %xmm2

    # Scalar remainder (n % 4)
    movq    %r10, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lstore

.Lscalar:
    vmovsd  (%rdi), %xmm3         # x
    vmovsd  (%r11), %xmm4         # A
    vmovsd  (%rsi), %xmm5         # B

    vmulsd  %xmm0, %xmm4, %xmm4   # A * alpha
    vmulsd  %xmm1, %xmm5, %xmm5   # B * beta

    vmulsd  %xmm3, %xmm4, %xmm4   # * x
    vmulsd  %xmm3, %xmm5, %xmm5

    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm2, %xmm2

    addq    $8, %rdi
    addq    $8, %r11
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar

.Lstore:
    vmovsd  %xmm2, (%r8)          # store y[i]
    addq    $8, %r8               # advance y pointer

    decq    %r10
    jnz     .Louter

.Lend:
    ret

.size gesummv, .-gesummv
