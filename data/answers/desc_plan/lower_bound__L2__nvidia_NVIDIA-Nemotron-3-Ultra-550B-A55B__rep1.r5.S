# lower_bound.S
# x86-64 AVX2 implementation of lower_bound
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)

.text
.globl lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp            # align stack to 16 bytes (6 pushes = 48, +8 = 56 -> 0 mod 16)

    # Register assignments per System V AMD64 ABI:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    movq %rdi, %rbx            # rbx = n (preserve n)
    movq %rdx, %r9             # r9 = q
    shrq $2, %r9               # r9 = q / 4 (number of vector groups)
    movq %rdx, %r10
    andq $3, %r10              # r10 = q % 4 (remainder keys)

    # Compute max_iter = floor(log2(n)) + 1
    movq %rbx, %rax
    bsrq %rax, %rax            # rax = floor(log2(n))
    incq %rax                  # rax = max_iter
    movq %rax, %r12            # r12 = max_iter (callee-saved)

    # Build constants
    vpcmpeqq %ymm7, %ymm7, %ymm7   # ymm7 = all ones (0xFFFFFFFFFFFFFFFF per lane)
    movq $1, %rax
    vpbroadcastq %rax, %ymm8       # ymm8 = 1 (broadcast to all lanes)

    # Vectorized loop: process 4 keys at a time
    testq %r9, %r9
    jz scalar_remainder

vec_group:
    vmovdqu (%rcx), %ymm0        # load 4 keys (unaligned)
    addq $32, %rcx               # advance keys pointer by 4*8 = 32 bytes

    vpxor %ymm1, %ymm1, %ymm1    # low = 0 (all lanes)
    vpbroadcastq %rbx, %ymm2     # high = n (broadcast to all lanes)

    movq %r12, %r11              # iteration counter = max_iter

binsearch_loop:
    # mid = low + (high - low) / 2  (unsigned arithmetic, no overflow)
    vpsubq %ymm1, %ymm2, %ymm3   # ymm3 = high - low
    vpsrlq $1, %ymm3, %ymm3      # ymm3 = (high - low) / 2
    vpaddq %ymm1, %ymm3, %ymm3   # ymm3 = low + (high - low)/2 = mid

    # Extract 4 mid indices from ymm3 (YMM) via two XMM halves
    vextracti128 $0, %ymm3, %xmm12   # low 2 mids (lane 0,1)
    vextracti128 $1, %ymm3, %xmm13   # high 2 mids (lane 2,3)

    # Process low 2 mids (xmm12) -> xmm14
    vpextrq $0, %xmm12, %rax         # mid0
    movq (%rsi,%rax,8), %rax
    vmovq %rax, %xmm14               # xmm14 = sorted[mid0]
    vpextrq $1, %xmm12, %rax         # mid1
    movq (%rsi,%rax,8), %rax
    vpinsrq $1, %rax, %xmm14         # xmm14 = [sorted[mid1], sorted[mid0]] (3-operand form)

    # Process high 2 mids (xmm13) -> xmm15
    vpextrq $0, %xmm13, %rax         # mid2
    movq (%rsi,%rax,8), %rax
    vmovq %rax, %xmm15               # xmm15 = sorted[mid2]
    vpextrq $1, %xmm13, %rax         # mid3
    movq (%rsi,%rax,8), %rax
    vpinsrq $1, %rax, %xmm15         # xmm15 = [sorted[mid3], sorted[mid2]]

    # Combine into ymm4: low 128 = xmm14, high 128 = xmm15
    vinserti128 $0, %xmm14, %ymm4    # ymm4[127:0] = xmm14 (3-operand form)
    vinserti128 $1, %xmm15, %ymm4    # ymm4[255:128] = xmm15

    # Compare: mask_low = (keys > sorted_mid)
    vpcmpgtq %ymm4, %ymm0, %ymm5   # ymm5 = -1 where key > sorted_mid
    # mask_high = ~mask_low
    vpxor %ymm5, %ymm7, %ymm6      # ymm6 = ~ymm5

    # mid + 1
    vpaddq %ymm8, %ymm3, %ymm9     # ymm9 = mid + 1

    # Update high = (mask_high & mid) | (mask_low & high)
    vpand %ymm6, %ymm3, %ymm10     # ymm10 = mask_high & mid
    vpand %ymm5, %ymm2, %ymm11     # ymm11 = mask_low & high
    vpor %ymm10, %ymm11, %ymm2     # ymm2 = new high

    # Update low = (mask_low & (mid+1)) | (mask_high & low)
    vpand %ymm5, %ymm9, %ymm10     # ymm10 = mask_low & (mid+1)
    vpand %ymm6, %ymm1, %ymm11     # ymm11 = mask_high & low
    vpor %ymm10, %ymm11, %ymm1     # ymm1 = new low

    decq %r11
    jnz binsearch_loop

    # Store 4 results
    vmovdqu %ymm1, (%r8)
    addq $32, %r8

    decq %r9
    jnz vec_group

# Scalar remainder loop (0-3 keys)
scalar_remainder:
    testq %r10, %r10
    jz done

scalar_loop:
    movq (%rcx), %r13            # load key
    addq $8, %rcx                # advance keys pointer
    xorq %rax, %rax              # low = 0
    movq %rbx, %r14              # high = n

scalar_binsearch:
    cmpq %rax, %r14
    jge scalar_store             # if low >= high, done

    movq %r14, %r15
    subq %rax, %r15
    shrq $1, %r15
    addq %rax, %r15              # r15 = mid = low + (high - low)/2

    movq (%rsi,%r15,8), %r11     # r11 = sorted[mid]
    cmpq %r13, %r11
    jge scalar_high              # if sorted[mid] >= key, high = mid

    leaq 1(%r15), %rax           # low = mid + 1
    jmp scalar_binsearch

scalar_high:
    movq %r15, %r14              # high = mid
    jmp scalar_binsearch

scalar_store:
    movq %rax, (%r8)             # store result
    addq $8, %r8                 # advance idx pointer
    decq %r10
    jnz scalar_loop

done:
    vzeroupper                   # clean up AVX state
    # Epilogue: restore callee-saved registers
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size lower_bound, .-lower_bound
