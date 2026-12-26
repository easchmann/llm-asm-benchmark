.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %rbx        # n
    movq    %rsi, %r13        # sorted
    movq    %rdx, %r14        # q
    movq    %rcx, %r15        # keys
    movq    %r8,  %r12        # idx

    # Compute max_iter = floor(log2(n)) + 1
    bsrq    %rbx, %r9         # r9 = floor(log2(n))
    incq    %r9               # r9 = max_iter

    # Compute vec_chunks = q / 4, remainder = q & 3
    movq    %r14, %r10
    shrq    $2, %r10          # r10 = q / 4 (vec_chunks)
    movq    %r14, %r11
    andq    $3, %r11          # r11 = q % 4 (remainder)

    # Prepare constants in vector registers
    vpxor       %ymm14, %ymm14, %ymm14          # ymm14 = zero
    vpcmpeqq    %ymm15, %ymm15, %ymm15          # ymm15 = all ones

    # Broadcast n to ymm12
    vmovq       %rbx, %xmm0
    vpbroadcastq %xmm0, %ymm12                  # ymm12 = n_vec

    # Broadcast 1 to ymm13
    movq        $1, %rax
    vmovq       %rax, %xmm0
    vpbroadcastq %xmm0, %ymm13                  # ymm13 = one_vec

    # Precompute n-1 for mid clamping
    vpsubq      %ymm13, %ymm12, %ymm8           # ymm8 = n - 1

    # Vectorized loop: process 4 keys per iteration
.vec_loop:
    testq       %r10, %r10
    jz          .scalar_remainder

    vmovdqu     (%r15), %ymm10                  # load 4 keys into ymm10
    vmovdqa     %ymm14, %ymm1                   # low = 0
    vmovdqa     %ymm12, %ymm2                   # high = n
    movq        %r9, %rcx                       # iteration counter

.bin_loop:
    vpaddq      %ymm2, %ymm1, %ymm3             # mid = low + high
    vpsrlq      $1, %ymm3, %ymm3                # mid >>= 1

    # Clamp mid to n-1 to avoid out-of-bounds gather when low==high==n
    vpcmpgtq    %ymm8, %ymm3, %ymm9             # mask = (mid > n-1)
    vmovdqa     %ymm9, %ymm0                    # move mask to ymm0 (implicit mask for blend)
    vblendvpd   %ymm8, %ymm3, %ymm3             # mid = blend(mid, n-1, mask)

    vpgatherqq  (%r13, %ymm3, 8), %ymm4         # gather sorted[mid]
    vpcmpgtq    %ymm4, %ymm10, %ymm5            # mask = (keys > sorted_mid)
    vpaddq      %ymm13, %ymm3, %ymm6            # mid + 1
    vpxor       %ymm15, %ymm5, %ymm7            # inverted mask

    # high = blend(high, mid, keys <= sorted_mid)  mask = inverted
    vmovdqa     %ymm7, %ymm0
    vblendvpd   %ymm3, %ymm2, %ymm2             # dest = high (ymm2), src1 = high, src2 = mid

    # low = blend(low, mid+1, keys > sorted_mid) mask = ymm5
    vmovdqa     %ymm5, %ymm0
    vblendvpd   %ymm6, %ymm1, %ymm1             # dest = low (ymm1), src1 = low, src2 = mid+1

    decq        %rcx
    jnz         .bin_loop

    vmovdqu     %ymm1, (%r12)                   # store 4 results
    addq        $32, %r15                       # keys += 4*8
    addq        $32, %r12                       # idx  += 4*8
    decq        %r10
    jnz         .vec_loop

# Scalar remainder for 1-3 keys
.scalar_remainder:
    testq       %r11, %r11
    jz          .done

    movq        %r11, %rcx
.scalar_loop:
    movq        (%r15), %rax                    # key
    xorq        %rdx, %rdx                      # low = 0
    movq        %rbx, %rsi                      # high = n

.scalar_bin_loop:
    cmpq        %rsi, %rdx
    jge         .scalar_done
    movq        %rdx, %r8
    addq        %rsi, %r8
    shrq        $1, %r8                         # mid = (low + high) / 2
    movq        (%r13, %r8, 8), %r9             # sorted[mid]
    cmpq        %rax, %r9
    jge         .scalar_high                    # if sorted[mid] >= key
    leaq        1(%r8), %rdx                    # low = mid + 1
    jmp         .scalar_bin_loop

.scalar_high:
    movq        %r8, %rsi                       # high = mid
    jmp         .scalar_bin_loop

.scalar_done:
    movq        %rdx, (%r12)                    # store result
    addq        $8, %r15                        # keys += 8
    addq        $8, %r12                        # idx  += 8
    decq        %rcx
    jnz         .scalar_loop

.done:
    vzeroupper

    # Restore callee-saved registers
    popq        %r15
    popq        %r14
    popq        %r13
    popq        %r12
    popq        %rbx

    ret

.size lower_bound, .-lower_bound
