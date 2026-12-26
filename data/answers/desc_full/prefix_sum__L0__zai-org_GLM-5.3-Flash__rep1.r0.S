# void prefix_sum(long n, const long *a, long *out)
# Computes the running (exclusive-prefix -> inclusive-prefix) sum of a into out.
# rdi = n, rsi = a, rdx = out
#
# Strategy: process 4 elements per iteration with AVX2 (vpaddq on 256-bit),
# carrying the last lane's running sum into a scalar that is re-broadcast
# for the next block. Any remainder (n % 4) is handled by a scalar loop.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    # rax = running scalar sum s (start at 0)
    xorl    %eax, %eax

    # rcx = index i
    xorl    %ecx, %ecx

    # r8 = n - 3 : last valid start index of a full 4-element block
    # (loop condition: i < n-3, i.e. i+4 <= n)
    leaq    -3(%rdi), %r8
    cmpq    %r8, %rcx
    jae     .Ltail

    # Set up initial broadcast of s into ymm0
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm0

.Lvec_loop:
    # load 4 elements a[i .. i+3]
    vmovdqu (%rsi,%rcx,8), %ymm1
    # add running sum broadcast
    vpaddq  %ymm0, %ymm1, %ymm1
    # store out[i .. i+3]
    vmovdqu %ymm1, (%rdx,%rcx,8)
    # new running sum = lane 3 of result
    vextracti128 $1, %ymm1, %xmm0
    vpextrq $1, %xmm0, %rax
    # re-broadcast for next block
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm0
    # i += 4
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec_loop

.Ltail:
    # scalar loop for remaining elements: i < n
    cmpq    %rdi, %rcx
    jae     .Ldone
.Ltail_loop:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, . - prefix_sum

    .section .note.GNU-stack,"",@progbits
