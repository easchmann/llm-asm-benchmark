    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save original arguments
    movq %rdi, %rbp          # n
    movq %rdx, %rbx          # q
    movq %rsi, %r12          # sorted pointer
    movq %rcx, %r13          # keys pointer
    movq %r8, %r14           # idx pointer

    # Vector part size
    movq %rbx, %r15
    andq $3, %r15            # r15 = q % 4
    movq %rbx, %rdx
    subq %r15, %rdx          # rdx = q_vec

    # Process vectors first
    testq %rdx, %rdx
    jz .L_scalar_tail

    movq %rdx, %rcx
    shrq $2, %rcx            # number of 4-element groups
    xorl %r8d, %r8d          # group index (0-based)

.L_vec_group:
    # Load 4 keys
    vmovdqu (%r13,%r8,8), %ymm0   # ymm0 = 4 keys

    # Initialize lo=0, hi=n
    vpxor %ymm1, %ymm1, %ymm1
    vmovq %rbp, %xmm2
    vpbroadcastq %xmm2, %ymm2     # hi = n

.L_vec_inner:
    # Check if any lo < hi
    vpcmpgtq %ymm1, %ymm2, %ymm3
    vpmovmskb %ymm3, %eax
    testl %eax, %eax
    jz .L_vec_done

    # mid = (lo + hi) >> 1
    vpaddq %ymm1, %ymm2, %ymm4
    vpsrlq $1, %ymm4, %ymm4

    # Gather sorted[mid]
    vpsllq $3, %ymm4, %ymm5
    vpxor %ymm6, %ymm6, %ymm6
    # vpgatherqq needs mask in dest (ymm7) - all ones
    movq $0, %rax
    // Actually need to set all bits in ymm6
    vpcmpeqd %ymm6, %ymm6, %ymm6  # all ones
    vpgatherqq %ymm6, (%r12,%ymm5), %ymm7   # gather into ymm7 using ymm6 as mask

    # Compare sorted[mid] < key
    vpcmpgtq %ymm0, %ymm7, %ymm8   # mask where sorted[mid] < key

    # Update lo: where true, lo = mid+1
    vpaddq %ymm4, %ymm8, %ymm9    # mid + mask (mask is 0 or 1)
    vpblendvb %ymm8, %ymm9, %ymm1, %ymm1   # new lo

    # Update hi: where false (mask=0), hi = mid
    vpblendvb %ymm8, %ymm2, %ymm4, %ymm2   # new hi

    jmp .L_vec_inner

.L_vec_done:
    vmovdqu %ymm1, (%r14,%r8,8)   # store results
    addq $4, %r8
    decq %rcx
    jnz .L_vec_group

.L_scalar_tail:
    testq %r15, %r15
    jz .L_done

    movq %rdx, %r8               # r8 = q_vec (start of tail)
    movq %r8, %rsi

.L_tail_loop:
    # Load key
    movq (%r13,%rsi,8), %rax

    # Scalar binary search
    xorl %ecx, %ecx             # lo = 0
    movq %rbp, %rdx             # hi = n

.L_tail_binary:
    cmpq %rdx, %rcx
    jge .L_tail_store

    movq %rcx, %r9
    addq %rdx, %r9
    shrq $1, %r9                # mid

    movq (%r12,%r9,8), %r10     # sorted[mid]
    cmpq %rax, %r10
    jl .L_tail_update_lo
    movq %r9, %rdx              # hi = mid
    jmp .L_tail_binary

.L_tail_update_lo:
    leaq 1(%r9), %rcx           # lo = mid + 1
    jmp .L_tail_binary

.L_tail_store:
    movq %rcx, (%r14,%rsi,8)
    incq %rsi
    decq %r15
    jnz .L_tail_loop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size lower_bound, .-lower_bound
