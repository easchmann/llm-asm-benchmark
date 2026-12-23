    .text
    .globl prefix_sum

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out

prefix_sum:
    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13

    # rax will hold running sum s
    xorl    %eax, %eax

    # Compute number of elements for main vector loop (multiple of 4)
    movq    %rdi, %rcx          # rcx = n
    andq    $-4, %rcx           # rcx = n & ~3  = n_main

    # Set up end pointer for vector loop
    leaq    (%rsi,%rcx,8), %r12 # r12 = a + 8*n_main
    movq    %rsi, %r8           # r8 = current read pointer (a)
    movq    %rdx, %r9           # r9 = current write pointer (out)

    # Vector main loop: process 4 longs per iteration (AVX2)
    cmpq    %r12, %r8
    jae     2f                  # if no elements, skip to scalar tail

1:  # vector loop body
    # Load 4 longs from a (unaligned)
    vmovdqu (%r8), %ymm0        # ymm0 = [a[i], a[i+1], a[i+2], a[i+3]]

    # Compute prefix sum within this vector (4 lanes)
    # Step 1: shift by 1 element
    vpermq  $0x39, %ymm0, %ymm1  # ymm1 = [a[i+3], a[i], a[i+1], a[i+2]]
    vpaddq  %ymm1, %ymm0, %ymm2  # ymm2 = lane0: a[i], lane1: a[i]+a[i+1], lane2: a[i+1]+a[i+2], lane3: a[i+2]+a[i+3]

    # Step 2: shift by 2 elements
    vpermq  $0x4E, %ymm0, %ymm1  # ymm1 = [a[i+2], a[i+3], a[i], a[i+1]]
    vpaddq  %ymm1, %ymm2, %ymm3  # ymm3 = lane0: a[i], lane1: a[i]+a[i+1], lane2: a[i]+a[i+1]+a[i+2], lane3: a[i+1]+a[i+2]+a[i+3]

    # Step 3: shift by 3 elements (to get lane3 = sum of all 4)
    vpermq  $0x93, %ymm0, %ymm1  # ymm1 = [a[i+1], a[i+2], a[i+3], a[i]]
    vpaddq  %ymm1, %ymm3, %ymm4  # ymm4 = lane0: a[i], lane1: a[i]+a[i+1], lane2: a[i]+a[i+1]+a[i+2], lane3: a[i]+a[i+1]+a[i+2]+a[i+3]

    # Now add previous scalar sum (rax) to all 4 lanes
    vmovq   %rax, %xmm5         # broadcast rax to all lanes
    vpbroadcastq %xmm5, %ymm5
    vpaddq  %ymm5, %ymm4, %ymm6 # ymm6 = prefix sums with previous total added

    # Store result to out
    vmovdqu %ymm6, (%r9)

    # Update running sum: add sum of the 4 original elements
    # The last lane of ymm4 already has that sum, so extract it
    vextracti128 $1, %ymm4, %xmm7  # high 128 bits -> xmm7
    vmovq   %xmm7, %rcx            # rcx = a[i+2] + a[i+3] (but we need full sum)
    # Better: use the last lane of ymm4 (which is total sum)
    vpermq  $0xFF, %ymm4, %ymm7   # broadcast lane3 to all lanes
    vmovq   %xmm7, %rcx           # rcx = total sum of this vector
    addq    %rcx, %rax            # rax += total

    # Advance pointers by 32 bytes (4 longs)
    addq    $32, %r8
    addq    $32, %r9
    cmpq    %r12, %r8
    jb      1b

2:  # Scalar tail: process remaining 0-3 elements
    movq    %rdi, %rcx          # rcx = n
    andq    $-4, %rcx            # rcx = n_main
    cmpq    %rcx, %rdi
    je      4f                   # if n == n_main, done

3:  # scalar tail loop
    movq    (%rsi,%rcx,8), %rbx  # load a[rcx]
    addq    %rbx, %rax           # s += a[rcx]
    movq    %rax, (%rdx,%rcx,8)  # out[rcx] = s
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      3b

4:  # epilogue
    vzeroupper                   # clear upper ymm state (good practice)
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
