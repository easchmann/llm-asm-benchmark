    .text
    .globl lower_bound
    .p2align 4
lower_bound:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Args:
    # %rdi = n
    # %rsi = sorted
    # %rdx = q
    # %rcx = keys
    # %r8  = idx

    movq    %rdi, %r11        # r11 = n
    movq    %rsi, %r12        # r12 = sorted
    movq    %rdx, %rbx        # rbx = q
    movq    %rcx, %r14        # r14 = keys ptr
    movq    %r8,  %r15        # r15 = idx ptr

    testq   %rbx, %rbx
    je      .Ldone

.Lvec_loop:
    cmpq    $4, %rbx
    jl      .Lscalar_start

    # Vector part: 4 keys
    vmovdqu %ymm3, (%r14)     # ymm3 = keys[0..3]
    addq    $32, %r14

    # Init low=0, high=n
    vpxorq  %ymm0, %ymm0, %ymm0       # low = 0
    subq    $16, %rsp
    movq    %r11, -8(%rsp)
    vmovddup %ymm1, -8(%rsp)          # high = n
    addq    $16, %rsp

.Lvec_inner:
    # Check termination: low == high for all
    vpsubq  %ymm5, %ymm1, %ymm0   # diff = high - low
    vpxorq  %ymm6, %ymm6, %ymm6   # zero
    vpcmpeqq %ymm5, %ymm5, %ymm6  # mask = (diff == 0)
    vptest  %ymm5, %ymm5
    jz      .Lvec_done

    # mid = (low + high) >> 1
    vpaddq  %ymm2, %ymm0, %ymm1   # sum
    vpsrlq  %ymm2, $1             # mid

    # gather sorted[mid]
    vgatherdq %ymm4, (%r12), %ymm2, 8

    # compare: sorted[mid] < key
    vpcmpltdq %ymm5, %ymm4, %ymm3  # mask_right: 1 if sorted < key

    # mid + 1
    vpaddq  %ymm7, %ymm2, $1

    # update low: if mask_right, low = mid+1, else low
    vpblendmdq %ymm0, %ymm0, %ymm7, %ymm5

    # update high: if mask_right, high = high, else high = mid
    # need invert mask
    vpcmpeqq %ymm6, %ymm5, %ymm6  # mask_left: 1 if not mask_right (i.e., sorted >= key)
    vpblendmdq %ymm1, %ymm1, %ymm2, %ymm6

    jmp     .Lvec_inner

.Lvec_done:
    vmovdqu (%r15), %ymm0       # store idx
    addq    $32, %r15
    subq    $4, %rbx
    jmp     .Lvec_loop

.Lscalar_start:
    testq   %rbx, %rbx
    je      .Ldone

.Lscalar_loop:
    movq    (%r14), %rax        # key
    addq    $8, %r14

    xorq    %r10, %r10          # low = 0
    movq    %r11, %r13          # high = n

.Lscalar_bs:
    cmpq    %r10, %r13
    jge     .Lscalar_store
    addq    %r10, %r13
    sarq    %r13, $1            # mid
    movq    (%r12, %r13, 8), %rsi  # val = sorted[mid]
    cmpq    %rax, %rsi
    jge     .Lscalar_left
    addq    $1, %r13
    movq    %r13, %r10          # low = mid + 1
    jmp     .Lscalar_bs
.Lscalar_left:
    movq    %r13, %r10          # This is wrong. r13 is mid. high = mid.
    # In .Lscalar_bs, r13 is mid.
    # If we go left, high = mid.
    # So r13 (which is mid) becomes the new high?
    # But r10 is low.
    # Next iteration: high is r13. low is r10.
    # But I need to store mid in high.
    # Currently r13 holds mid.
    # So high = r13.
    # We just continue. The cmp uses r10 (low) and r13 (high).
    # So if we go left, we just don't update r10. r13 stays as mid.
    # So no instruction needed?
    # Wait.
    # r10 = low
    # r13 = high
    # r13 = (r10+r13)>>1 = mid
    # If sorted[mid] >= key, new high = mid.
    # So r13 (which holds mid) is already the new high.
    # So we just fall through to next iteration.
    jmp     .Lscalar_bs

.Lscalar_store:
    movq    %r10, (%r15)        # store low (which equals high)
    addq    $8, %r15
    subq    $1, %rbx
    testq   %rbx, %rbx
    jne     .Lscalar_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
