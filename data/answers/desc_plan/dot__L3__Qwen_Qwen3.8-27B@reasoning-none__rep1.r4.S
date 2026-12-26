    .text
    .globl dot

# double dot(long n, const double *x, const double *y)
# System V ABI: edi=n, rsi=x, rdx=y, return in xmm0

dot:
    # If n < 4, go directly to scalar path
    cmpq    $4, %rdi
    jb      .Lsmall_n

    # Vector path: process 4 elements at a time using YMM registers
    vpxor   %ymm1, %ymm1, %ymm1       # zero ymm1 accumulator

.Lvec_loop:
    vmovupd (%rsi), %ymm2              # load 4 doubles from x
    vmovupd (%rdx), %ymm3              # load 4 doubles from y
    vmulpd  %ymm2, %ymm3, %ymm3        # element-wise multiply
    vaddpd  %ymm3, %ymm1, %ymm1        # accumulate
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lvec_loop

    # Horizontal sum of ymm1's 4 elements
    # ymm1 = [s0, s1, s2, s3]
    # Extract low 128 bits: xmm2 = [s0, s1]
    # Extract high 128 bits: xmm3 = [s2, s3]
    vextractf128 $0, %ymm1, %xmm2      # xmm2 = [s0, s1]
    vextractf128 $1, %ymm1, %xmm3      # xmm3 = [s2, s3]
    vaddpd  %xmm2, %xmm3, %xmm3        # xmm3 = [s0+s2, s1+s3]
    # Now we need to add the two elements in xmm3
    # Use shuffle to swap them and add
    vshufpd $1, %xmm3, %xmm3, %xmm4    # xmm4 = [s1+s3, s0+s2]
    vaddpd  %xmm3, %xmm4, %xmm3        # xmm3 = [total, total]

    # Load the total into xmm0 using the low 64 bits of xmm3
    # In SSE2/AVX, we can use vmovsd from register? No, vmovsd requires memory or m128.
    # Instead, we can use the fact that xmm3[0] and xmm3[1] are both the total.
    # We'll use a trick: move the low double of xmm3 to xmm0.
    # Since vmovsd can take an XMM register in 3-operand AVX form: vmovsd src, dst
    # But the source must be a memory or XMM. Let's use:
    #   vmovsd %xmm3, %xmm0  -- this copies the entire XMM, but the low double is what we want.
    # Actually, the entire xmm3 has [total, total], so xmm0 will get that, and the return
    # uses only the low double, which is correct.
    vmovap  %xmm3, %xmm0

    # Transition to scalar for remaining elements
    jmp     .Lscalar

.Lsmall_n:
    vxorpd  %xmm0, %xmm0, %xmm0        # zero xmm0 for scalar-only path

.Lscalar:
    test    %rdi, %rdi
    jbe     .Lret

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    test    %rdi, %rdi
    jnz     .Lscalar_loop

.Lret:
    vzeroupper
    ret
