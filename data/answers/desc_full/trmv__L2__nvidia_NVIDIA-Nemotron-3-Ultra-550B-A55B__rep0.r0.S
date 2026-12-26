.text
.globl trmv
.type trmv, @function
.align 16
trmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n, rsi = L, rdx = x, rcx = y
    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # L
    movq    %rdx, %r14        # x
    movq    %rcx, %r15        # y

    # Precompute row stride in bytes: n * 8
    leaq    (%r12,%r12,4), %r11   # r11 = n*5? Wait, need n*8.
    # Actually: leaq (%r12,%r12,4) -> r12 + 4*r12 = 5*r12. Not 8.
    # Better: leaq (,%r12,8), %r11
    leaq    (,%r12,8), %r11       # r11 = n * 8 (row stride in bytes)

    xorq    %rbx, %rbx            # i = 0
    movq    %r13, %rbp            # row_ptr = L

    testq   %r12, %r12
    jle     .Ldone                # n <= 0 (should not happen per spec)

.Louter_loop:
    # Compute y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator (4 doubles)
    xorq    %rcx, %rcx            # j = 0

    # Vectorized loop: process 4 elements at a time while j+3 <= i
    movq    %rbx, %rdx
    subq    $3, %rdx              # rdx = i - 3
    cmpq    %rcx, %rdx
    jl      .Lscalar_loop         # if i < 3, skip vector loop

.Lvector_loop:
    vmovupd (%rbp,%rcx,8), %ymm1      # load 4 elements from L row
    vmovupd (%r14,%rcx,8), %ymm2      # load 4 elements from x
    vmulpd  %ymm2, %ymm1, %ymm1       # multiply
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
    addq    $4, %rcx
    cmpq    %rcx, %rdx
    jge     .Lvector_loop

.Lscalar_loop:
    # Scalar remainder for j from rcx to i inclusive
    vxorpd  %xmm3, %xmm3, %xmm3   # scalar accumulator
    cmpq    %rcx, %rbx
    jl      .Lhorizontal_sum      # no scalar elements if rcx > i

.Lscalar_body:
    vmovsd  (%rbp,%rcx,8), %xmm4
    vmulsd  (%r14,%rcx,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rcx
    cmpq    %rcx, %rbx
    jge     .Lscalar_body

.Lhorizontal_sum:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Add scalar remainder
    vaddsd  %xmm3, %xmm0, %xmm0
    # Store result
    vmovsd  %xmm0, (%r15,%rbx,8)

    # Next row
    incq    %rbx
    addq    %r11, %rbp            # row_ptr += n*8
    cmpq    %rbx, %r12
    jg      .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmv, .-trmv
