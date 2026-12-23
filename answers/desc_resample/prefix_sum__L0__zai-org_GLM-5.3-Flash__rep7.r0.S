# void prefix_sum(long n, const long *a, long *out)
#
# Computes the inclusive prefix sum (running total) of a[] into out[].
#
# Algorithm: process 4 elements per iteration with AVX2.
# For a block x = (x0,x1,x2,x3):
#   shifted = (x0, x0, x1, x2)          (vpermq rotate-right by one lane)
#   scan    = x + shifted               -> (?, x0+x1, x1+x2, x2+x3)
#   scan    = blend lane0 with x        -> (x0, x0+x1, x0+x1+x2, x0+x1+x2+x3)
#   scan   += broadcast(running)        -> final prefix values for the block
# The new running sum is lane 3 of the stored block, reloaded and broadcast.
# Remaining 0..3 elements are handled with a scalar loop.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    movq    %rdi, %rcx                # rcx = remaining count
    vpxor   %ymm3, %ymm3, %ymm3       # ymm3 = broadcast of running sum (starts at 0)
    xorl    %eax, %eax                # rax = element index
    cmpq    $4, %rcx
    jb      .Ltail

.Lloop:
    vmovdqu  (%rsi,%rax,8), %ymm1     # x = (x0,x1,x2,x3)
    vpermq   $0x90, %ymm1, %ymm0      # shifted = (x0, x0, x1, x2)
    vpaddq   %ymm0, %ymm1, %ymm0      # (?, x0+x1, x1+x2, x2+x3)
    vpblendd $0x01, %ymm1, %ymm0, %ymm0   # lane0 <- x0: (x0, x0+x1, x0+x1+x2, x0+x1+x2+x3)
    vpaddq   %ymm3, %ymm0, %ymm0      # add running prefix from previous blocks
    vmovdqu  %ymm0, (%rdx,%rax,8)     # store block of 4 results

    # running sum (s) is now out[index+3]; reload it and re-broadcast
    movq         24(%rdx,%rax,8), %r10
    movq         %r10, %xmm1
    vpbroadcastq %xmm1, %ymm3

    addq    $4, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lloop

.Ltail:
    vmovq   %xmm3, %r10               # r10 = running sum (scalar)
    testq   %rcx, %rcx
    jz      .Ldone
.Lsloop:
    movq    (%rsi,%rax,8), %r11
    addq    %r11, %r10
    movq    %r10, (%rdx,%rax,8)
    incq    %rax
    decq    %rcx
    jnz     .Lsloop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
