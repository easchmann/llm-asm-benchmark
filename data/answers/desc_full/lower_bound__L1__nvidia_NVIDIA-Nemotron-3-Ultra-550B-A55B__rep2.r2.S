.arch x86-64-avx2
.text
.globl lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    # void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
    # RDI = n, RSI = sorted, RDX = q, RCX = keys, R8 = idx

    push %rbx                     # save callee-saved RBX
    mov %rdi, %rbx                # RBX = n (preserve for scalar tail)

    # Compute chunk count (q/4) and tail count (q%4)
    mov %rdx, %rax                # RAX = q
    shr $2, %rax                  # RAX = q/4 (number of 4-key chunks)
    and $3, %rdx                  # RDX = q%4 (tail count)
    mov %rax, %r9                 # R9 = chunk count

    # Broadcast n to YMM8 (constant high initial value)
    movq %rbx, %xmm8
    vpbroadcastq %xmm8, %ymm8     # YMM8 = n (4 copies)

    # Constant 1 in YMM7 for mid+1
    mov $1, %eax
    movq %rax, %xmm7
    vpbroadcastq %xmm7, %ymm7     # YMM7 = 1

    test %r9, %r9
    jz 2f                         # jump to scalar tail if no full chunks

    .p2align 4
1:  # Vectorized binary search for 4 keys (AVX2)
    # Initialize low=0, high=n
    vxorpd %ymm0, %ymm0, %ymm0    # YMM0 = low = 0
    vmovdqa %ymm8, %ymm1          # YMM1 = high = n

    # Load 4 keys
    vmovdqu (%rcx), %ymm3         # YMM3 = keys[0..3]
    add $32, %rcx                 # advance keys pointer

    .p2align 4
3:  # Binary search loop
    # mid = (low + high) >> 1
    vpaddq %ymm0, %ymm1, %ymm2    # YMM2 = low + high
    vpsrlq $1, %ymm2, %ymm2       # YMM2 = mid

    # Active mask: high > low
    vpcmpgtq %ymm0, %ymm1, %ymm9  # YMM9 = (high > low) ? -1 : 0
    vptest %ymm9, %ymm9           # set ZF if all lanes inactive
    jz 4f                         # if no active lanes, done

    # Gather sorted[mid] for active lanes
    vmovdqa %ymm9, %ymm4          # YMM4 = active mask (for gather)
    vpgatherqq (%rsi,%ymm2,8), %ymm4  # YMM4 = sorted[mid] (masked load)

    # Compare: mask_gt = (keys > sorted[mid])
    vpcmpgtq %ymm4, %ymm3, %ymm5  # YMM5 = (keys > sorted[mid]) ? -1 : 0

    # Combine with active mask: only update active lanes
    vpand %ymm9, %ymm5, %ymm5     # YMM5 = active_mask & mask_gt

    # mid+1
    vpaddq %ymm7, %ymm2, %ymm6    # YMM6 = mid + 1

    # new_low = (mask & (mid+1)) | (~mask & low)
    vpand %ymm5, %ymm6, %ymm4     # YMM4 = mask & (mid+1)
    vpandn %ymm5, %ymm0, %ymm6    # YMM6 = ~mask & low
    vpor %ymm4, %ymm6, %ymm0      # YMM0 = new_low

    # new_high = (mask & high) | (~mask & mid)
    vpand %ymm5, %ymm1, %ymm4     # YMM4 = mask & high
    vpandn %ymm5, %ymm2, %ymm5    # YMM5 = ~mask & mid
    vpor %ymm4, %ymm5, %ymm1      # YMM1 = new_high

    jmp 3b                        # next iteration

4:  # Store results (low == high)
    vmovdqu %ymm0, (%r8)          # store 4 indices
    add $32, %r8                  # advance idx pointer

    dec %r9
    jnz 1b                        # process next chunk

2:  # Scalar tail processing (q % 4 keys)
    test %rdx, %rdx
    jz 9f                         # no tail, exit

    .p2align 4
5:  # Scalar binary search for one key
    mov (%rcx), %r10              # load key
    add $8, %rcx                  # advance keys pointer

    xor %r11, %r11                # low = 0
    mov %rbx, %rax                # high = n

    .p2align 4
6:
    cmp %r11, %rax
    jle 7f                        # if low >= high, done

    mov %r11, %rdi
    add %rax, %rdi
    shr $1, %rdi                  # mid = (low+high)/2
    mov (%rsi,%rdi,8), %r9        # R9 = sorted[mid]
    cmp %r9, %r10
    jl 8f                         # if sorted[mid] < key -> low = mid+1

    mov %rdi, %rax                # high = mid
    jmp 6b

8:
    lea 1(%rdi), %r11             # low = mid+1
    jmp 6b

7:
    mov %r11, (%r8)               # store result
    add $8, %r8                   # advance idx pointer
    dec %rdx
    jnz 5b                        # next tail key

9:
    pop %rbx                      # restore RBX
    ret

.size lower_bound, .-lower_bound
