# prefix_sum(long n, const long *a, long *out)
# System V AMD64: rdi = n, rsi = a, rdx = out
# Computes out[i] = a[0] + ... + a[i]
# Uses AVX (128-bit integer ops) with a 4-element vectorized main loop
# and a scalar tail. Running prefix sum carried in xmm2 (lane 0).

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    vpxor   %xmm2, %xmm2, %xmm2        # xmm2.lane0 = running prefix (0)
    xorl    %ecx, %ecx                # i = 0
    leaq    -3(%rdi), %rax            # rax = n - 3 (last index for full 4-block)

main_loop:
    cmpq    %rax, %rcx                # i < n - 3 ?
    jge     tail_setup

    # Load 4 elements: xmm0 = [a_i, a_i+1, a_i+2, a_i+3]
    vmovdqu (%rsi,%rcx,8), %xmm0

    # In-block inclusive prefix scan:
    vpslldq $4, %xmm0, %xmm1           # shift left by one qword (zero fill)
    vpaddq  %xmm1, %xmm0, %xmm0        # [a0, a0+a1, a1+a2, a2+a3]
    vpslldq $8, %xmm0, %xmm1           # shift left by two qwords
    vpaddq  %xmm1, %xmm0, %xmm0        # [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Broadcast running total (lane 0 of xmm2) to all lanes
    vpshufd $0, %xmm2, %xmm2
    # Add running prefix
    vpaddq  %xmm2, %xmm0, %xmm0
    vmovdqu %xmm0, (%rdx,%rcx,8)

    # New running total = total of this block (broadcast dword 3 to all lanes)
    vpshufd $0xff, %xmm0, %xmm2

    addq    $4, %rcx
    jmp     main_loop

tail_setup:
    movq    %xmm2, %r8                # scalar running prefix sum
tail_loop:
    cmpq    %rdi, %rcx
    jge     done

    movq    (%rsi,%rcx,8), %rax
    addq    %rax, %r8
    movq    %r8, (%rdx,%rcx,8)
    addq    $1, %rcx
    jmp     tail_loop

done:
    ret

    .size   prefix_sum, . - prefix_sum
