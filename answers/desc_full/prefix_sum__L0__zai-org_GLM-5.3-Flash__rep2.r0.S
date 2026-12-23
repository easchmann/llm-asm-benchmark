# void prefix_sum(long n, const long *a, long *out)
#
# System V AMD64 calling convention:
#   n   -> %rdi  (number of elements, n >= 1)
#   a   -> %rsi  (input array,  n qwords)
#   out -> %rdx  (output array, n qwords, does not overlap a)
#
# Computes out[i] = a[0] + a[1] + ... + a[i]  (inclusive prefix sum).
#
# Strategy: AVX2 vector loop processes 4 qwords per iteration using an
# in-register inclusive scan plus a broadcast carry vector; a scalar loop
# handles the tail (n % 4 elements).

    .text
    .globl prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax                      # i = 0
    xorl    %r9d, %r9d                      # s = 0 (scalar running sum for tail)
    vpxor   %xmm3, %xmm3, %xmm3             # ymm3: carry (broadcast) vector = 0
    vpxor   %xmm4, %xmm4, %xmm4             # ymm4: zero vector for blends

    # ---- vector loop: 4 elements per iteration while (i + 4) <= n ----
.Lvec_loop:
    leaq    4(%rax), %rcx
    cmpq    %rdi, %rcx
    ja      .Ltail                          # fewer than 4 elements left

    vmovdqu (%rsi,%rax,8), %ymm0            # t = a[i .. i+3]

    # In-register inclusive scan of the 4 loaded elements:
    vpermq  $0x00, %ymm0, %ymm1             # broadcast t[0] to all lanes
    vpblendd $0xFC, %ymm4, %ymm1, %ymm1     # zero lane 0 -> [0, t0, t0, t0]
    vpaddq  %ymm1, %ymm0, %ymm0             # [a0, a0+a1, a2, a3]

    vpermq  $0x55, %ymm0, %ymm1             # broadcast current lane 1
    vpblendd $0xF0, %ymm4, %ymm1, %ymm1     # keep lanes 2..3 -> [0,0,t1,t1]
    vpaddq  %ymm1, %ymm0, %ymm0             # [a0, a0+a1, a0+a1+a2, a3]

    vpermq  $0xAA, %ymm0, %ymm1             # broadcast current lane 2
    vpblendd $0xC0, %ymm4, %ymm1, %ymm1     # keep lane 3 -> [0,0,0,t2]
    vpaddq  %ymm1, %ymm0, %ymm0             # [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add carry from previous block (running sum up to i-1):
    vpaddq  %ymm3, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx,%rax,8)            # out[i..i+3] = result

    # Update scalar running sum s (equals last lane, sum through i+3)
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $1, %xmm1, %r9                  # s = out[i+3]

    # New carry vector = broadcast of last lane
    vpermq  $0xFF, %ymm0, %ymm3

    addq    $4, %rax
    cmpq    %rdi, %rax
    jl      .Lvec_loop

    vzeroupper
    ret

    # ---- scalar loop for the remaining (n % 4) elements ----
.Ltail:
    vzeroupper
.Lscalar_loop:
    cmpq    %rdi, %rax
    jge     .Ldone
    addq    (%rsi,%rax,8), %r9              # s += a[i]
    movq    %r9, (%rdx,%rax,8)              # out[i] = s
    incq    %rax
    jmp     .Lscalar_loop
.Ldone:
    ret

    .size   prefix_sum, . - prefix_sum
