.text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n (length), rsi = x (pointer)
    # Return value in xmm0

    # Clear vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # If n < 4, skip vector loop entirely
    cmp     $4, %rdi
    jl      .scalar_loop

    # Compute largest multiple of 4 <= n
    mov     %rdi, %rax
    and     $-4, %rax

    # Vector loop: process 4 doubles per iteration
    xor     %rcx, %rcx                # i = 0
.vector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1      # load x[i..i+3] (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1       # square each element
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate

    add     $4, %rcx
    cmp     %rax, %rcx
    jne     .vector_loop

    # Horizontal reduction of ymm0 -> xmm0 (low 64 bits hold sum)
    vextractf128 $1, %ymm0, %xmm1     # upper 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0       # add upper to lower (now 2 lanes)
    # Add the two lanes: swap and add scalar
    vpermilpd $1, %xmm0, %xmm1        # swap the two doubles in xmm0 -> xmm1
    vaddsd  %xmm1, %xmm0, %xmm0       # low lane now holds total sum

.scalar_loop:
    # rcx = current index, process remaining elements one by one
    cmp     %rdi, %rcx
    jge     .done_scalar

    movsd   (%rsi,%rcx,8), %xmm1      # load x[i]
    mulsd   %xmm1, %xmm1              # square
    addsd   %xmm1, %xmm0              # accumulate into low lane of xmm0

    inc     %rcx
    jmp     .scalar_loop

.done_scalar:
    vsqrtsd %xmm0, %xmm0, %xmm0       # square root of sum
    vzeroupper                        # clear upper YMM state
    ret

.size nrm2, .-nrm2
