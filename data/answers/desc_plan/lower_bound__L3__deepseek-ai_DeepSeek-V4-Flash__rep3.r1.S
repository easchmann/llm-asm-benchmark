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

    # Save arguments
    movq %rdi, %rbp        # n
    movq %rdx, %rbx        # q
    movq %rsi, %r12        # sorted
    movq %rcx, %r13        # keys
    movq %r8, %r14         # idx

    # Compute q_vec and q_tail
    movq %rbx, %r15
    andq $3, %r15          # r15 = q % 4
    movq %rbx, %rdx
    subq %r15, %rdx        # rdx = q_vec

    # If no vector part, skip
    testq %rdx, %rdx
    jz .L_scalar_tail_setup

    # Process vector groups
    movq %rdx, %rcx
    shrq $2, %rcx          # number of groups
    xorl %r8d, %r8d        # group index (0-based, 4 per group)

.L_vec_group:
    # Load 4 keys
    vmovdqu (%r13,%r8,8), %ymm0    # keys

    # Initialize lo = 0, hi = n (broadcast)
    vpxor %ymm1, %ymm1, %ymm1
    vmovq %rbp, %xmm2
    vpbroadcastq %xmm2, %ymm2      # hi = n

.L_vec_inner:
    # Check if any lo < hi
    vpcmpgtq %ymm1, %ymm2, %ymm3
    vpmovmskb %ymm3, %eax
    testl %eax, %eax
    jz .L_vec_done

    # mid = (lo + hi) >> 1
    vpaddq %ymm1, %ymm2, %ymm4
    vpsrlq $1, %ymm4, %ymm4

    # Prepare gather: offset = mid * 8
    vpsllq $3, %ymm4, %ymm5
    # Set all ones mask in ymm6 (dest of gather)
    vpcmpeqd %ymm6, %ymm6, %ymm6
    # Gather: dest ymm7 (mask=ymm6, value ignored)
    vpgatherqq %ymm6, (%r12,%ymm5), %ymm7

    # Compare sorted[mid] < key  (signed compare: ymm7 < ymm0?)
    vpcmpgtq %ymm0, %ymm7, %ymm8   # set where sorted[mid] < key

    # For lanes where mask=1: lo = mid+1  (mask+mid)
    vpaddq %ymm4, %ymm8, %ymm9     # mid + mask (mask 0 or 1)
    # Blend lo: if mask=1 use ymm9 else old lo
    vpblendvb %ymm8, %ymm9, %ymm1, %ymm1

    # For lanes where mask=0: hi = mid
    vpblendvb %ymm8, %ymm2, %ymm4, %ymm2

    jmp .L_vec_inner

.L_vec_done:
    # Store lo results
    vmovdqu %ymm1, (%r14,%r8,8)
    addq $4, %r8
    decq %rcx
    jnz .L_vec_group

.L_scalar_tail_setup:
    # Tail start index = q_vec
    movq %rdx, %rsi        # rsi = q_vec (first tail index)

.L_scalar_tail:
    testq %r15, %r15
    jz .L_done

    # Load key
    movq (%r13,%rsi,8), %rax

    # Scalar binary search
    xorl %ecx, %ecx        # lo = 0
    movq %rbp, %rdx        # hi = n

.L_tail_binary:
    cmpq %rdx, %rcx
    jge .L_tail_store

    movq %rcx, %r9
    addq %rdx, %r9
    shrq $1, %r9           # mid

    movq (%r12,%r9,8), %r10
    cmpq %rax, %r10
    jl .L_tail_update_lo
    movq %r9, %rdx
    jmp .L_tail_binary

.L_tail_update_lo:
    leaq 1(%r9), %rcx
    jmp .L_tail_binary

.L_tail_store:
    movq %rcx, (%r14,%rsi,8)
    incq %rsi
    decq %r15
    jnz .L_scalar_tail

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size lower_bound, .-lower_bound
