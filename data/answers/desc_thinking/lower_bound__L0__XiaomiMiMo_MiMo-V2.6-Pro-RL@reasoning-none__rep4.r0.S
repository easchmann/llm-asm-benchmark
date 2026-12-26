    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    push   %r12
    push   %r13
    push   %r14

    test   %rcx, %rcx           # q == 0?
    jle    .Ldone_ptr

    mov    %rdx, %r8            # r8 = keys
    mov    %r8, %r9
    mov    %rcx, %rax
    shl    $3, %rax
    add    %rax, %r9            # r9 = keys_end

    vpbroadcastq %rdi, %ymm8   # mhi = n (broadcasted)

.Louter_loop:
    vmovdqu (%r8), %ymm7       # key = keys[t]

    # Initialize vectorized search boundaries
    vpxor  %ymm10, %ymm10, %ymm10 # mlo = 0
    vmovdqa %ymm8, %ymm11         # mhi = n

    # Initialize vectorized mids for the first iteration
    # mmid = {1, 1, 2, 2}
    vmovdqa .Lconst_medians(%rip), %ymm12
    vpsubq %ymm10, %ymm12, %ymm2    # tmp = medians - mlo = {1, 1, 2, 2}
    vpsrlq $1, %ymm2, %ymm2         # tmp = tmp / 2 = {0, 0, 1, 1}
    vpaddq %ymm10, %ymm2, %mmid     # mmid = mlo + tmp = {0, 0, 1, 1}

.Ldo_search:
    # Check for convergence
    vextracti128 $0, %mmid, %xmm0   # xmm0 = mmid[0:1]
    vextracti128 $1, %mmid, %xmm1   # xmm1 = mmid[2:3]
    vmovq  %xmm1, %rax
    vmovq  %xmm0, %r12
    cmp    %rax, %r12
    je     .Lscalar_fallback

    # Gather from sorted
    vpsllq $3, %mmid, %ymm3         # byte_offsets = mid * 8
    vextracti128 $0, %ymm3, %xmm0
    vextracti128 $1, %ymm3, %xmm1
    vmovd  %xmm0, %eax
    pextrd $2, %xmm0, %r12d
    pextrd $2, %xmm1, %r13d
    vmovd  %xmm1, %r14d
    vmovq  (%rsi,%rax), %xmm0
    vpinsrq $1, (%rsi,%r12), %xmm0, %xmm0
    vmovq  (%rsi,%r14), %xmm1
    vpinsrq $1, (%rsi,%r13), %xmm1, %xmm1
    vinserti128 $1, %xmm1, %ymm0, %mval

    # Compare: mask = (mval < key)
    vpcmpgtq %mval, %ymm7, %mask

    # Update lo boundaries for next iteration
    # mlo_next = where(mask, mmid + 1, mlo)
    vpaddq .Lconst_ones(%rip), %mmid, %ymm13 # tmp_lo = mmid + 1
    vpblendvb %mask, %ymm13, %mlo, %mlo

    # Update hi boundaries for next iteration
    # mhi_next = where(mask, mhi, mmid)
    vpblendvb %mask, %mhi, %mmid, %mhi

    # Update mids for the next iteration
    # mmid = mlo + (mhi - mlo) / 2
    vpsubq %mlo, %mhi, %ymm2           # tmp = mhi - mlo
    vpsrlq $1, %ymm2, %ymm2            # tmp = (mhi - mlo) / 2
    vpaddq %mlo, %ymm2, %mmid          # mmid = mlo + (mhi - mlo) / 2

    # Prefetching
    lea    (%rsi,%r10,8), %rax         # prefetch address
    prefetcht0 (%rax)

    jmp    .Ldo_search

.Lscalar_fallback:
    # The scalar fallback handles the final step of the binary search,
    # particularly when the search key is larger than all elements.
    # It uses the bounds from the last vectorized iteration.
    vmovq  %xmm10, %lo_idx    # lo from last iteration (from xmm10's low lane)
    vextracti128 $0, %ymm11, %xmm0 # Extract high from mhi
    vmovq  %xmm0, %hi_idx     # hi from last iteration

    cmp    %hi_idx, %lo_idx
    jge    .Lstore_result

.Lscalar_search_loop:
    mov    %lo_idx, %rax
    add    %hi_idx, %rax
    shr    $1, %rax           # mid = (lo + hi) / 2

    mov    (%rsi,%rax,8), %r11
    cmp    %r11, %ymm7_low    # cmp key, sorted[mid]
    jle    .Lupdate_hi

    lea    1(%rax), %lo_idx   # lo = mid + 1
    jmp    .Lscalar_loop_end

.Lupdate_hi:
    mov    %rax, %hi_idx     # hi = mid

.Lscalar_loop_end:
    cmp    %hi_idx, %lo_idx
    jl     .Lscalar_search_loop

.Lstore_result:
    mov    %lo_idx, (%rcx)     # idx[t] = lo

.Ldone_t:
    add    $32, %r8            # keys++
    add    $8, %rcx            # idx++
    cmp    %r9, %r8
    jl     .Louter_loop

.Ldone_ptr:
    vzeroupper
    pop    %r14
    pop    %r13
    pop    %r12
    ret

    .section .rodata
.Lconst_ones:
    .quad 1, 1, 1, 1
.Lconst_medians:
    .quad 1, 1, 2, 2

    .section .note.GNU-stack,"",@progbits
