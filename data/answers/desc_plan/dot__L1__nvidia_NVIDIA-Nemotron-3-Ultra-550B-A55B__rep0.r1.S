.section .text
.globl dot
.type dot, @function

dot:
    # RDI = n, RSI = x, RDX = y
    # Save n in R8 for remainder calculation
    movq    %rdi, %r8

    # vec_count = n / 4
    shrq    $2, %rdi

    # rem = n % 4
    andq    $3, %r8

    # Zero vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 doubles per iteration
    testq   %rdi, %rdi
    jz      .Lscalar_entry

.Lvec_loop:
    vmovupd (%rsi), %ymm1          # load 4 doubles from x
    vmovupd (%rdx), %ymm2          # load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1    # ymm1 = x * y
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate
    addq    $32, %rsi              # advance x by 4*8 bytes
    addq    $32, %rdx              # advance y by 4*8 bytes
    subq    $1, %rdi
    jnz     .Lvec_loop

.Lscalar_entry:
    # Scalar cleanup for remaining 0-3 elements
    testq   %r8, %r8
    jz      .Lhsum

    movq    %r8, %rcx              # remainder count

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1          # load one double from x
    vmulsd  (%rdx), %xmm1, %xmm1   # multiply by y
    vaddsd  %xmm1, %xmm0, %xmm0    # accumulate into low 64 bits of ymm0
    addq    $8, %rsi               # advance x by 8 bytes
    addq    $8, %rdx               # advance y by 8 bytes
    subq    $1, %rcx
    jnz     .Lscalar_loop

.Lhsum:
    # Horizontal reduction of ymm0 (4 partial sums) to xmm0
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits (lanes 2,3) -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = [lane0+lane2, lane1+lane3]
    vshufpd $1, %xmm0, %xmm0, %xmm1# swap the two lanes: xmm1 = [lane1+lane3, lane0+lane2]
    vaddsd  %xmm1, %xmm0, %xmm0    # xmm0[0] = (lane0+lane2) + (lane1+lane3) = total sum

    ret

.size dot, .-dot
