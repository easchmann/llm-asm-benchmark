.text
.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    # Clear vector accumulator (4 lanes)
    vxorpd  %ymm0, %ymm0, %ymm0

    # Initialize element index i = 0
    xor     %rcx, %rcx

    # Compute largest multiple of 4 <= n
    mov     %rdi, %rax
    and     $-4, %rax            # rax = n & -4
    test    %rax, %rax
    jz      .Lscalar             # n < 4 → skip vector loop

    # Vector loop: process 4 doubles per iteration
.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1         # load x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1  # multiply by y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0          # accumulate
    add     $4, %rcx
    cmp     %rax, %rcx
    jl      .Lvector

    # Horizontal reduction of ymm0 → xmm0 (low lane holds sum)
    vextractf128 $1, %ymm0, %xmm1   # upper 128 bits → xmm1
    vaddpd       %xmm1, %xmm0, %xmm0  # add upper to lower
    vhaddpd      %xmm0, %xmm0, %xmm0  # add the two remaining lanes

.Lscalar:
    # Scalar epilogue for remaining (n % 4) elements
    cmp     %rdi, %rcx
    jge     .Ldone

    vmovsd (%rsi,%rcx,8), %xmm1      # load x[i]
    vmulsd (%rdx,%rcx,8), %xmm1, %xmm1  # multiply by y[i]
    vaddsd %xmm1, %xmm0, %xmm0       # accumulate (low lane only)

    inc     %rcx
    jmp     .Lscalar

.Ldone:
    vzeroupper
    ret
