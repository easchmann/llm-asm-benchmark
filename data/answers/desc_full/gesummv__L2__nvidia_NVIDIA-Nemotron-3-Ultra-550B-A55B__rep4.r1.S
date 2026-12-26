.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    pushq   %rbx                # save callee-saved rbx (used for y)
    pushq   %r12                # save callee-saved r12 (used for row index i)

    # Move arguments to convenient registers
    movq    %rdi, %r11          # r11 = n
    movq    %r8,  %r10          # r10 = x
    movq    %r9,  %rbx          # rbx = y
    # alpha in xmm0, beta in xmm1
    vmovapd %xmm0, %xmm2        # xmm2 = alpha
    vmovapd %xmm1, %xmm3        # xmm3 = beta

    # Prepare row pointers and constants
    movq    %rsi, %rdi          # rdi = rowA = A
    # rdx = B (already)
    # rcx = tmp (already)
    xorl    %r12d, %r12d        # r12 = i = 0

    # Compute n4 (largest multiple of 4 <= n) and n8 = n*8
    movq    %r11, %r8
    andq    $-4, %r8            # r8 = n4
    leaq    (,%r11,8), %r9      # r9 = n*8 (n8)

    # ---------- First loop: tmp = A * x ----------
.Louter1:
    vxorpd  %ymm0, %ymm0, %ymm0     # clear vector accumulator
    xorq    %rax, %rax              # j = 0

    # Vectorized inner loop (step 4)
.Lvec1:
    vmovupd (%rdi,%rax,8), %ymm1    # load A[i, j:j+3]
    vmovupd (%r10,%rax,8), %ymm5    # load x[j:j+3]
    vmulpd  %ymm5, %ymm1, %ymm1     # multiply
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $4, %rax
    cmpq    %r8, %rax
    jl      .Lvec1

    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Scalar remainder loop
.Lscalar1:
    cmpq    %r11, %rax
    jge     .Lstore_tmp
    vmovsd  (%rdi,%rax,8), %xmm1    # A[i, j]
    vmovsd  (%r10,%rax,8), %xmm5    # x[j]
    vmulsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar1

.Lstore_tmp:
    vmovsd  %xmm0, (%rcx,%r12,8)    # tmp[i] = dot product

    # Advance to next row
    addq    %r9, %rdi               # rowA += n*8
    incq    %r12
    cmpq    %r11, %r12
    jl      .Louter1

    # ---------- Second loop: y = alpha*tmp + beta*B*x ----------
    xorl    %r12d, %r12d            # i = 0
    movq    %rdx, %rdi              # rdi = rowB = B

.Louter2:
    vmovsd  (%rcx,%r12,8), %xmm4    # xmm4 = tmp[i]
    vxorpd  %ymm0, %ymm0, %ymm0     # clear vector accumulator
    xorq    %rax, %rax              # j = 0

    # Vectorized inner loop
.Lvec2:
    vmovupd (%rdi,%rax,8), %ymm1    # load B[i, j:j+3]
    vmovupd (%r10,%rax,8), %ymm5    # load x[j:j+3]
    vmulpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %r8, %rax
    jl      .Lvec2

    # Horizontal sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Scalar remainder
.Lscalar2:
    cmpq    %r11, %rax
    jge     .Lcompute_y
    vmovsd  (%rdi,%rax,8), %xmm1    # B[i, j]
    vmovsd  (%r10,%rax,8), %xmm5    # x[j]
    vmulsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar2

.Lcompute_y:
    vmulsd  %xmm2, %xmm4, %xmm4     # tmp[i] * alpha
    vmulsd  %xmm3, %xmm0, %xmm0     # (Bx)[i] * beta
    vaddsd  %xmm4, %xmm0, %xmm0     # y[i] = alpha*tmp[i] + beta*(Bx)[i]
    vmovsd  %xmm0, (%rbx,%r12,8)    # store y[i]

    # Next row
    addq    %r9, %rdi               # rowB += n*8
    incq    %r12
    cmpq    %r11, %r12
    jl      .Louter2

    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
