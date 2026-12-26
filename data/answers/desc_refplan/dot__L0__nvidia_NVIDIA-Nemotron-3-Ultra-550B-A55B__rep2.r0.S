.section .text
.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    # Compute vector loop limit (largest multiple of 4 <= n)
    mov     %rdi, %rax
    and     $-4, %rax                 # rax = n & -4

    # Zero the vector accumulator (4 doubles)
    vxorpd  %ymm0, %ymm0, %ymm0

    # Vector loop index
    xor     %rcx, %rcx                # rcx = 0

.Lvector_loop:
    cmp     %rax, %rcx
    jge     .Lvector_done

    # Load 4 doubles from x (unaligned)
    vmovupd (%rsi,%rcx,8), %ymm1
    # Multiply by 4 doubles from y (unaligned)
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    # Accumulate
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %rcx
    jmp     .Lvector_loop

.Lvector_done:
    # Horizontal reduction of ymm0 to xmm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # add high to low  (xmm0 = [s0+s2, s1+s3])
    vhaddpd %xmm0, %xmm0, %xmm0       # horizontal add   (xmm0 = [sum, sum])

    # Scalar remainder loop (rax = vector limit, rdi = n)
    cmp     %rdi, %rax
    jge     .Lscalar_done

.Lscalar_loop:
    vmovsd  (%rsi,%rax,8), %xmm1      # load x[i]
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1 # multiply by y[i]
    vaddsd  %xmm1, %xmm0, %xmm0       # accumulate
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lscalar_loop

.Lscalar_done:
    vzeroupper                        # clear upper YMM state, keep xmm0
    ret

.size dot, .-dot
