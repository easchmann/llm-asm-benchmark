    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

prefix_sum:
    movq    %rdi, %rcx          # rcx = n
    movq    %rsi, %r8           # r8 = a
    movq    %rdx, %r9           # r9 = out

    testq   %rcx, %rcx
    jz      .Ldone

    cmpq    $4, %rcx
    jle     .Lscalar

    # Vectorized loop for full 4-element chunks
    xorl    %eax, %eax          # carry = 0
    movq    %rcx, %r10
    shrq    $2, %r10            # number of 4-element chunks
    xorl    %r11d, %r11d        # index

.Lvector_loop:
    vmovdqu (%r8,%r11,8), %ymm0   # load 4 longs: [a0,a1,a2,a3]

    # Compute prefix sums within the chunk
    vmovdqa %ymm0, %ymm1
    vpslldq $8, %ymm1, %ymm1    # [0,a0,a1,a2]
    vpaddq  %ymm0, %ymm1, %ymm1 # [a0,a0+a1,a1+a2,a2+a3]

    vmovdqa %ymm1, %ymm2
    vpslldq $8, %ymm2, %ymm2    # [0,0,a0,a0+a1]
    vpaddq  %ymm1, %ymm2, %ymm2 # [a0,a0+a1,a0+a1+a2,a0+a1+a2+a3]

    # Add carry
    vmovq   %rax, %xmm3
    vpbroadcastq %xmm3, %ymm3
    vpaddq  %ymm2, %ymm3, %ymm3

    # Store result
    vmovdqu %ymm3, (%r9,%r11,8)

    # Update carry = last element of result
    vextracti128 $1, %ymm3, %xmm4
    vmovq   %xmm4, %rax

    addq    $4, %r11
    decq    %r10
    jnz     .Lvector_loop

.Lhandle_remainder:
    movq    %rcx, %r10
    andq    $3, %r10
    testq   %r10, %r10
    jz      .Ldone

.Lscalar_loop:
    movq    (%r8,%r11,8), %rdx
    addq    %rdx, %rax
    movq    %rax, (%r9,%r11,8)
    incq    %r11
    decq    %r10
    jnz     .Lscalar_loop
    jmp     .Ldone

.Lscalar:
    xorl    %eax, %eax
    xorl    %r11d, %r11d
.Lscalar_small:
    movq    (%r8,%r11,8), %rdx
    addq    %rdx, %rax
    movq    %rax, (%r9,%r11,8)
    incq    %r11
    cmpq    %rcx, %r11
    jl      .Lscalar_small

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum
