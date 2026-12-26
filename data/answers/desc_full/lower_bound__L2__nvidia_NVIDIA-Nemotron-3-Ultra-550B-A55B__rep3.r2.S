.section .text
.p2align 4
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # Save callee-saved register r12 (used to hold n)
    pushq   %r12

    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    movq    %rdi, %r12            # r12 = n

    # Set up vector constants
    vpxor   %ymm0, %ymm0, %ymm0           # ymm0 = 0
    vpcmpeqq %ymm8, %ymm0, %ymm0          # ymm8 = all ones (0xFFFFFFFFFFFFFFFF)
    movq    %r12, %xmm1
    vpbroadcastq %xmm1, %ymm9             # ymm9 = broadcast n
    movq    $1, %rax
    vmovq   %rax, %xmm1
    vpbroadcastq %xmm1, %ymm10            # ymm10 = broadcast 1

    # Process keys in groups of 4
    movq    %rdx, %rax            # rax = q
    shrq    $2, %rax              # rax = number of full groups (q/4)
    xorq    %r9, %r9              # r9 = processed key count (index)
    testq   %rax, %rax
    jz      1f                    # skip vector loop if no full groups

# Vector loop for full groups of 4 keys
2:  # start of group processing
    vmovdqu (%rcx,%r9,8), %ymm1           # load 4 keys -> ymm1
    vpxor   %ymm2, %ymm2, %ymm2           # ymm2 = low = 0
    vmovdqa %ymm9, %ymm3                  # ymm3 = high = n

    # Binary search loop for this group
3:  # loop condition: any lane with low < high?
    vpcmpgtq %ymm4, %ymm3, %ymm2          # ymm4 = (high > low) i.e. low < high
    vptest   %ymm4, %ymm4
    jz       4f                           # exit if all low >= high

    vpaddq   %ymm5, %ymm2, %ymm3          # ymm5 = mid = low + high
    vpsrlq   $1, %ymm5, %ymm5             # mid = mid / 2 (unsigned)
    # gather: indices in ymm5, base rsi, dest/mask ymm6 (mask reloaded each iter)
    vmovdqa  %ymm8, %ymm6                 # set mask to all ones
    vpgatherqq %ymm5, (%rsi), %ymm6       # ymm6 = sorted[mid] (gather)
    vpcmpgtq %ymm7, %ymm1, %ymm6          # ymm7 = cmp = (keys > sorted[mid])
    vpaddq   %ymm11, %ymm5, %ymm10        # ymm11 = mid + 1

    # Update low = blend(low, mid+1, cmp)
    vmovdqa  %ymm2, %ymm12                # temp = low
    vpandn   %ymm7, %ymm12, %ymm12        # temp = low & ~cmp
    vpand    %ymm7, %ymm11, %ymm11        # ymm11 = (mid+1) & cmp
    vpor     %ymm11, %ymm12, %ymm2        # low = temp | ymm11

    # Update high = blend(high, mid, ~cmp)
    vmovdqa  %ymm3, %ymm12                # temp = high
    vpand    %ymm7, %ymm12, %ymm12        # temp = high & cmp
    vpandn   %ymm7, %ymm5, %ymm5          # ymm5 = mid & ~cmp
    vpor     %ymm5, %ymm12, %ymm3         # high = temp | ymm5

    jmp      3b

4:  # store results for this group
    vmovdqu  %ymm2, (%r8,%r9,8)           # store low to idx
    addq     $4, %r9
    decq     %rax
    jnz      2b

# Scalar loop for remaining keys (0-3)
1:
    cmpq    %r9, %rdx
    jbe     9f                            # done if r9 >= q

5:  # scalar binary search for key at index r9
    movq    (%rcx,%r9,8), %r10            # r10 = key
    xorq    %r11, %r11                    # r11 = low = 0
    movq    %r12, %rdi                    # rdi = high = n

6:  # while (low < high)
    cmpq    %r11, %rdi
    jbe     7f                            # exit if high <= low
    movq    %r11, %rax
    addq    %rdi, %rax
    shrq    %rax                          # rax = mid = (low+high)/2
    cmpq    %r10, (%rsi,%rax,8)           # compare key with sorted[mid] (sorted[mid] - key)
    jl      8f                            # if sorted[mid] < key (SF!=OF), low = mid + 1
    movq    %rax, %rdi                    # else high = mid
    jmp     6b
8:
    leaq    1(%rax), %r11                 # low = mid + 1
    jmp     6b
7:
    movq    %r11, (%r8,%r9,8)             # store low to idx
    incq    %r9
    cmpq    %r9, %rdx
    jne     5b

9:  # epilogue
    popq    %r12
    ret

.size lower_bound, .-lower_bound
