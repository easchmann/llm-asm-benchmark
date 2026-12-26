.section .text
.globl lower_bound
.type lower_bound, @function
.p2align 4

lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    movq    %rdx, %rbx        # rbx = q (remaining count)
    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = sorted
    movq    %rcx, %r14        # r14 = keys
    movq    %r8,  %r15        # r15 = idx

    # Broadcast n into ymm6
    vmovq   %r12, %xmm0
    vpbroadcastq %xmm0, %ymm6

    # Broadcast 1 into ymm7
    movq    $1, %rax
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm7

    # Vectorized loop: process 4 keys per iteration
vector_loop:
    cmpq    $4, %rbx
    jl      scalar_cleanup

    # Load 4 keys
    vmovdqu (%r14), %ymm0
    addq    $32, %r14

    # Initialize low = 0, high = n
    vpxor   %ymm1, %ymm1, %ymm1       # ymm1 = low = 0
    vmovdqa %ymm6, %ymm2              # ymm2 = high = n

search_loop:
    # mid = (low + high) >> 1
    vpaddq  %ymm2, %ymm1, %ymm3       # ymm3 = low + high
    vpsrlq  $1, %ymm3, %ymm3          # ymm3 = mid

    # Gather sorted[mid]
    vpcmpeqq %ymm5, %ymm5, %ymm5      # ymm5 = all-ones mask
    vpgatherqq (%r13, %ymm3, 8), %ymm5, %ymm4   # ymm4 = sorted[mid]

    # Compare: mask = (keys > vals)  i.e., vals < keys
    vpcmpgtq %ymm4, %ymm0, %ymm5      # ymm5 = mask

    # mid_plus1 = mid + 1
    vpaddq  %ymm7, %ymm3, %ymm8       # ymm8 = mid + 1

    # Blend: low = mask ? mid+1 : low; high = mask ? mid : high
    vblendvpd %ymm5, %ymm8, %ymm1, %ymm1
    vblendvpd %ymm5, %ymm3, %ymm2, %ymm2

    # Check if any low < high
    vpcmpgtq %ymm1, %ymm2, %ymm9      # ymm9 = (high > low)
    vptest  %ymm9, %ymm9
    jnz     search_loop

    # Store results
    vmovdqu %ymm1, (%r15)
    addq    $32, %r15

    subq    $4, %rbx
    jmp     vector_loop

# Scalar cleanup for remaining 1-3 keys
scalar_cleanup:
    testq   %rbx, %rbx
    jz      done

scalar_loop:
    movq    (%r14), %rax              # key
    addq    $8, %r14

    xorq    %rdi, %rdi                # low = 0
    movq    %r12, %rsi                # high = n

scalar_search:
    cmpq    %rdi, %rsi
    jge     scalar_store
    leaq    (%rdi, %rsi), %rcx
    shrq    %rcx                      # mid = (low + high) / 2
    movq    (%r13, %rcx, 8), %rdx     # sorted[mid]
    cmpq    %rax, %rdx
    jl      scalar_low                # if sorted[mid] < key
    movq    %rcx, %rsi                # high = mid
    jmp     scalar_search

scalar_low:
    leaq    1(%rcx), %rdi             # low = mid + 1
    jmp     scalar_search

scalar_store:
    movq    %rdi, (%r15)
    addq    $8, %r15
    decq    %rbx
    jnz     scalar_loop

done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
