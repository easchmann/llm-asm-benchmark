	.text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
    push   rbx
    push   r12
    push   r13
    push   r14
    push   r15

    # System V ABI arguments:
    #   %rdi = n, %rsi = sorted, %rdx = q, %rcx = keys, %r8 = idx

    mov    r12, rsi            # r12 = sorted
    mov    r13, rcx            # r13 = keys
    mov    r14, r8             # r14 = idx
    mov    r15, rdx            # r15 = q
    # %rdi = n (preserved)

    # Stack constants in our frame
    mov    qword ptr [rsp], 1
    mov    qword ptr [rsp+8], rdi       # n
    mov    rax, rdi
    dec    rax
    mov    qword ptr [rsp+16], rax      # n-1

    # Running pointers
    mov    rcx, r13            # rcx = current key position
    mov    rdx, r14            # rdx = current idx position

    # Number of 4-element SIMD groups
    mov    rax, r15
    and    rax, -4
    shr    rax, 2
    mov    rbx, rax            # rbx = group counter

    test   rbx, rbx
    jz     .Lscalar_start

.Lgroup_loop:
    # Load 4 keys
    vmovdqu ymm0, (rcx)
    add    rcx, 32

    # Initialize: lo = 0, hi = n
    vpxor        ymm1, ymm1, ymm1       # lo = 0
    vpbroadcastq ymm2, 8(%rsp)          # hi = n

.Lbs_iter:
    # mid = (lo + hi) >> 1
    vpaddq   ymm3, ymm1, ymm2
    vsrliq   ymm3, ymm3, 1

    # Termination check: all lanes have lo == hi?
    vpcmpeqq ymm4, ymm1, ymm2           # done mask
    vpmovmskb eax, ymm4
    cmp    eax, 15
    je     .Lstore_group

    # Clamp mid to [0, n-1] to avoid OOB gather on done lanes
    vpbroadcastq ymm7, 16(%rsp)         # n-1
    vpminuq  ymm3, ymm3, ymm7           # mid = min(mid, n-1)

    # Gather sorted[mid[i]] for each of the 4 lanes
    vpsllq   ymm5, ymm3, 3              # byte offset = mid * 8
    vgatherqpd ymm5, (r12), ymm6        # ymm6[i] = sorted[mid[i]]

    # ge_mask[i] = (sorted[mid[i]] >= keys[i])
    vpcmpeqq  ymm15, ymm1, ymm1         # all_ones
    vpcmpgtdq ymm8, ymm0, ymm6          # (keys > gathered) mask
    vpxor     ymm9, ymm8, ymm15         # ge = ~(keys > gathered)

    # active = ~done
    vpxor    ymm10, ymm4, ymm15

    # Update hi: where (ge & active), hi = mid
    vpand        ymm11, ymm9, ymm10
    vblendvmaskq ymm2, ymm2, ymm3, ymm11

    # Update lo: where (~ge & active), lo = mid + 1
    vpbroadcastq ymm12, (%rsp)          # broadcast 1
    vpaddq   ymm12, ymm3, ymm12         # mid + 1
    vpxor    ymm13, ymm9, ymm15         # ~ge
    vpand    ymm14, ymm13, ymm10        # update_lo_mask
    vblendvmaskq ymm1, ymm1, ymm12, ymm14

    jmp    .Lbs_iter

.Lstore_group:
    vmovdqu (rdx), ymm1                 # store answers (lo) to idx
    add    rdx, 32
    dec    rbx
    jne    .Lgroup_loop

.Lscalar_start:
    # Handle remaining 0-3 keys with scalar binary search
    mov    rbx, r15
    and    rbx, 3
    test   rbx, rbx
    jz     .Ldone

.Lscalar_key:
    mov    r9, (rcx)                    # r9 = key
    add    rcx, 8
    xor    r10d, r10d                   # lo = 0
    mov    r11, rdi                     # hi = n

.Lscalar_bs:
    cmp    r10, r11
    jge    .Lscalar_result
    lea    rax, [r10 + r11]
    shr    rax, 1                       # rax = mid
    cmp    (r12 + rax*8), r9           # r9 - sorted[mid]
    jle    .Lscalar_go_left             # sorted[mid] >= key → go left
    lea    r10, [rax + 1]              # lo = mid + 1
    jmp    .Lscalar_bs

.Lscalar_go_left:
    mov    r11, rax                     # hi = mid

.Lscalar_result:
    mov    (rdx), r10                   # idx = lo
    add    rdx, 8
    dec    rbx
    jne    .Lscalar_key

.Ldone:
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbx
    ret

	.size lower_bound, .-lower_bound
	.section .note.GNU-stack,"",@progbits
