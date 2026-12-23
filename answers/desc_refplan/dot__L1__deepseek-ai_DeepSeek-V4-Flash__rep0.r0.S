    .text
    .globl dot
dot:
    # rdi = n, rsi = x, rdx = y
    # We use ymm0 as accumulator of 4 partial sums
    vxorpd %ymm0, %ymm0, %ymm0

    # Compute rax = n & ~3, i.e. largest multiple of 4 <= n
    mov    %rdi, %rax
    and    $-4, %rax

    # Vector loop index = rcx
    xor    %ecx, %ecx
    cmp    %rax, %rcx
    jge    .Lvector_done

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %rcx
    cmp     %rax, %rcx
    jl      .Lvector_loop
.Lvector_done:

    # Reduce ymm0: add upper 128 bits to lower
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Now xmm0 has two sums: [sum0+sum2, sum1+sum3]
    # Shuffle and add to combine
    vpermilpd $1, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Scalar remainder loop from rcx to n
    cmp     %rdi, %rcx
    jge     .Lscalar_done
.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lscalar_loop
.Lscalar_done:

    vzeroupper
    ret

    .size dot, .-dot
