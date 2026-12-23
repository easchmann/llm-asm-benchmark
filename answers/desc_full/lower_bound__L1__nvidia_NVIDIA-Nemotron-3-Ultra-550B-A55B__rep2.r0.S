#include <asm/asm.h>

.text
.globl lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    # void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
    # RDI = n, RSI = sorted, RDX = q, RCX = keys, R8 = idx

    # Compute chunk count (q/4) and tail count (q%4)
    mov     %rdx, %rax            # rax = q
    shr     $2, %rax              # rax = q/4 (number of 4-key chunks)
    and     $3, %rdx              # rdx = q%4 (tail count)

    # Broadcast n to YMM8 (constant high initial value)
    movq    %rdi, %xmm8
    vpbroadcastq %xmm8, %ymm8     # ymm8 = n (4 copies)

    # Constant 1 in YMM7 for mid+1
    mov     $1, %rax
    movq    %rax, %xmm7
    vpbroadcastq %xmm7, %ymm7     # ymm7 = 1

    test    %rax, %rax
    jz      2f                    # jump to scalar tail if no full chunks

    .p2align 4
1:  # Vectorized binary search for 4 keys (AVX2)
    # Initialize low=0, high=n
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = low = 0
    vmovdqa %ymm8, %ymm1          # ymm1 = high = n

    # Load 4 keys
    vmovdqu (%rcx), %ymm3         # ymm3 = keys[0..3]
    add     $32, %rcx             # advance keys pointer

    .p2align 4
3:  # Binary search loop
    # mid = (low + high) >> 1
    vaddq   %ymm0, %ymm1, %ymm2   # ymm2 = low + high
    vpsrlq  $1, %ymm2, %ymm2      # ymm2 = mid

    # Active mask: high > low
    vpcmpgtq %ymm0, %ymm1, %ymm5  # ymm5 = (high > low) ? -1 : 0
    vptest  %ymm5, %ymm5          # set ZF if all lanes inactive
    jz      4f                    # if no active lanes, done

    # Gather sorted[mid] for active lanes
    vmovdqa %ymm5, %ymm4          # ymm4 = active mask (for gather)
    vpgatherqq (%rsi,%ymm2,8), %ymm4  # ymm4 = sorted[mid] (masked load)

    # Compare: mask_gt = (keys > sorted[mid])
    vpcmpgtq %ymm4, %ymm3, %ymm5  # ymm5 = (keys > sorted[mid]) ? -1 : 0

    # mid+1
    vpaddq  %ymm7, %ymm2, %ymm6   # ymm6 = mid + 1

    # new_low = (mask_gt & (mid+1)) | (~mask_gt & low)
    vpand   %ymm5, %ymm6, %ymm4   # ymm4 = mask_gt & (mid+1)
    vpandn  %ymm5, %ymm0, %ymm6   # ymm6 = ~mask_gt & low
    vpor    %ymm4, %ymm6, %ymm0   # ymm0 = new_low

    # new_high = (mask_gt & high) | (~mask_gt & mid)
    vpand   %ymm5, %ymm1, %ymm4   # ymm4 = mask_gt & high
    vpandn  %ymm5, %ymm2, %ymm5   # ymm5 = ~mask_gt & mid
    vpor    %ymm4, %ymm5, %ymm1   # ymm1 = new_high

    jmp     3b                    # next iteration

4:  # Store results (low == high)
    vmovdqu %ymm0, (%r8)          # store 4 indices
    add     $32, %r8              # advance idx pointer

    dec     %rax
    jnz     1b                    # process next chunk

2:  # Scalar tail processing (q % 4 keys)
    test    %rdx, %rdx
    jz      9f                    # no tail, exit

    .p2align 4
5:  # Scalar binary search for one key
    mov     (%rcx), %r9           # load key
    add     $8, %rcx              # advance keys pointer

    xor     %r10, %r10            # low = 0
    mov     %rdi, %r11            # high = n (rdi still holds n)

    .p2align 4
6:
    cmp     %r10, %r11
    jle     7f                    # if low >= high, done

    mov     %r10, %rax
    add     %r11, %rax
    shr     $1, %rax              # mid = (low+high)/2
    mov     (%rsi,%rax,8), %rdi   # rdi = sorted[mid] (overwrite n, okay)
    cmp     %rdi, %r9
    jl      8f                    # if sorted[mid] < key -> low = mid+1

    mov     %rax, %r11            # high = mid
    jmp     6b

8:
    lea     1(%rax), %r10         # low = mid+1
    jmp     6b

7:
    mov     %r10, (%r8)           # store result
    add     $8, %r8               # advance idx pointer
    dec     %rdx
    jnz     5b                    # next tail key

9:
    ret

.size lower_bound, .-lower_bound
