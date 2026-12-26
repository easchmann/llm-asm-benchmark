    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save non-volatile registers (System V ABI)
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save parameters and scaling factors
    movq    %rdi, %r12          # n
    movq    %r8, %r15           # x
    movq    %r9, %rbx           # y
    vmovapd %xmm0, %xmm8        # alpha
    vmovapd %xmm1, %xmm9        # beta

    # Use rsi as pointer to current row of A, rdx for row of B
    # Initially they point to A and B (first row)
    # r10 = i (row index), r11 = j (column index), rax = remaining

    xorq    %r10, %r10          # i = 0

.Lrow_loop:
    cmpq    %r12, %r10
    jge     .Lend

    # Zero accumulators
    vxorpd  %ymm0, %ymm0, %ymm0   # vector sum for A*x
    vxorpd  %ymm1, %ymm1, %ymm1   # vector sum for B*x
    vxorpd  %xmm5, %xmm5, %xmm5   # scalar tail for A*x
    vxorpd  %xmm6, %xmm6, %xmm6   # scalar tail for B*x

    xorq    %r11, %r11           # j = 0
    movq    %r12, %rax           # remaining = n

    # If n >= 4, process 4 elements per iteration with AVX2
    cmpq    $4, %rax
    jl      .Lafter_vec

.Lvec_loop:
    # Load and multiply-accumulate 4 doubles at a time
    vmovupd (%rsi,%r11,8), %ymm2   # A_row[j..j+3]
    vmovupd (%r15,%r11,8), %ymm3   # x[j..j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm0 # ymm0 += ymm2 * ymm3

    vmovupd (%rdx,%r11,8), %ymm4   # B_row[j..j+3]
    vfmadd231pd %ymm4, %ymm3, %ymm1 # ymm1 += ymm4 * ymm3

    addq    $4, %r11
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lvec_loop

.Lafter_vec:
    # Handle remaining 0..3 elements
    testq   %rax, %rax
    jz      .Lrow_finish

.Ltail_loop:
    # Scalar tail processing
    movsd   (%rsi,%r11,8), %xmm2   # A_row[j]
    movsd   (%r15,%r11,8), %xmm3   # x[j]
    vmulsd  %xmm2, %xmm3, %xmm2    # A*x[j]
    vaddsd  %xmm2, %xmm5, %xmm5    # accumulate tail A

    movsd   (%rdx,%r11,8), %xmm2   # B_row[j]
    vmulsd  %xmm2, %xmm3, %xmm2    # B*x[j]
    vaddsd  %xmm2, %xmm6, %xmm6    # accumulate tail B

    incq    %r11
    decq    %rax
    jnz     .Ltail_loop

.Lrow_finish:
    # Reduce vector sums (ymm0 and ymm1) to scalar doubles
    # ymm0: [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm2  # xmm2 = [s2, s3]
    vaddpd  %xmm2, %xmm0, %xmm0    # xmm0 = [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0 = [s0+s2+s1+s3, same]  (low = sum)

    vextractf128 $1, %ymm1, %xmm2  # high lane of ymm1
    vaddpd  %xmm2, %xmm1, %xmm1    # xmm1 = [t0+t2, t1+t3]
    vhaddpd %xmm1, %xmm1, %xmm1    # xmm1 = [t0+t2+t1+t3, same]

    # Add scalar tail sums
    vaddsd  %xmm5, %xmm0, %xmm0    # sumA = vec_sumA + tail_sumA
    vaddsd  %xmm6, %xmm1, %xmm1    # sumB = vec_sumB + tail_sumB

    # y[i] = alpha * sumA + beta * sumB
    vmulsd  %xmm8, %xmm0, %xmm0    # alpha * sumA
    vmulsd  %xmm9, %xmm1, %xmm1    # beta * sumB
    vaddsd  %xmm1, %xmm0, %xmm0    # alpha*sumA + beta*sumB
    movsd   %xmm0, (%rbx,%r10,8)   # y[i] = result

    # Advance row pointers to next row (add n * 8 bytes)
    leaq    (%rsi,%r12,8), %rsi
    leaq    (%rdx,%r12,8), %rdx
    incq    %r10                  # i++
    jmp     .Lrow_loop

.Lend:
    vzeroupper                    # clear upper YMM parts (AVX/AVX2 transition)
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
