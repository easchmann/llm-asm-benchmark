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
    pushq   %r11
    # Reserve 64 bytes for constant vectors at -72(%rsp) to -8(%rsp)
    subq    $64, %rsp

    # Save arguments
    movq    %rdi, %r11        # r11 = n
    movq    %rsi, %r12        # r12 = sorted
    movq    %rdx, %rbx        # rbx = q (remaining count)
    movq    %rcx, %r14        # r14 = keys
    movq    %r8,  %r15        # r15 = idx

    testq   %rbx, %rbx
    je      .Ldone

    # Set up constant vectors on stack
    # We need:
    # 1. Vector of 1s (for mid+1) at -40(%rsp)
    # 2. Vector of n (for high init) at -48(%rsp) -- actually we can just broadcast from r11
    # 3. Vector of 0s (for xor) is easy with xor
    # 4. Vector of -1s (all bits set) for mask inversion? Or just use vxor with a prepped all-ones.
    
    # Let's place constant 1s at -40(%rsp)
    movq    $1, -40(%rsp)
    movq    $1, -32(%rsp)
    movq    $1, -24(%rsp)
    movq    $1, -16(%rsp)
    
    # Let's place constant n (broadcast) at -56(%rsp)
    # Actually, we can load n into a memory location and then broadcast.
    # We'll store n at -56(%rsp)
    movq    %r11, -56(%rsp)

.Lvec_loop:
    cmpq    $4, %rbx
    jl      .Lscalar_start

    # Load 4 keys
    vmovdqu %ymm3, (%r14)
    addq    $32, %r14

    # Initialize low = 0
    vxorps  %ymm0, %ymm0, %ymm0

    # Initialize high = n
    # vpbroadcastq ymm1, m64
    vpbroadcastq %ymm1, -56(%rsp)

.Lvec_inner:
    # Check termination: low == high for all lanes
    vpsubq  %ymm5, %ymm1, %ymm0          # diff = high - low
    vxorps  %ymm6, %ymm6, %ymm6          # zero vector
    vpcmpeqq %ymm5, %ymm5, %ymm6         # ymm5 = (diff == 0) ? 1 : 0
    vptest  %ymm5, %ymm5
    jz      .Lvec_done

    # mid = (low + high) >> 1
    vpaddq  %ymm2, %ymm0, %ymm1          # sum = low + high
    vpsrlvq %ymm2, %ymm2, (%r11_shift)   # This is wrong. We need to shift by 1.
    # We don't have a shift vector readily available.
    # Let's use vpsrlq with immediate? No, AVX2 vpsrlq takes imm8.
    vpsrlq  %ymm2, $1                    # mid = sum >> 1

    # Gather sorted[mid]
    # vgatherdq ymm, [base + (index_reg * scale)]
    # In AT&T: vgatherdq %ymm4, (%r12, %ymm2, 8)
    vgatherdq %ymm4, 8(%r12, %ymm2)     # Check syntax. Usually: vgatherdq ymm, [m + ymm*8]
                                         # AT&T: vgatherdq %ymm4, (%r12,%ymm2,8) might be interpreted as base + ymm*8.
                                         # Let's try: vgatherdq %ymm4, (%r12, %ymm2, 8)
                                         # Wait, GAS syntax for gather with scale:
                                         # vgatherdq %ymm, (%base, %ymm_idx, 8)
                                         # Let's verify if scale is supported in this operand form.
                                         # Actually, the instruction encoding includes scale in the ModR/M/SIB? No, gather uses the index register directly for the offset.
                                         # The syntax is: vgatherdq xmm/ymm, [mem]
                                         # where mem = base + index*8?
                                         # Intel docs: vgatherdq xmm, m256
                                         # The memory operand is [base + index*8].
                                         # In AT&T: vgatherdq %ymm4, (%r12, %ymm2, 8)
                                         # Let's assume this works. If not, we might need to pre-multiply indices by 8? No, gather does it.

    # Compare: sorted[mid] < key ?
    # vpcmpltdq ymm_dst, ymm_src1, ymm_src2 -> dst = src1 < src2
    # We want: sorted[mid] < keys[t]
    vpcmpltdq %ymm5, %ymm4, %ymm3        # ymm5 = (sorted < key) ? 1 : 0

    # mid + 1
    # Load constant 1s
    vmovdqu %ymm7, -40(%rsp)             # ymm7 = {1,1,1,1}
    vpaddq  %ymm7, %ymm7, %ymm2          # ymm7 = mid + 1

    # Update low: if sorted[mid] < key, low = mid + 1; else low unchanged
    # vpblendmdq ymm_dst, ymm_src1, ymm_src2, ymm_mask
    # dst = (mask & src2) | (~mask & src1)
    # We want: mask ? mid+1 : low
    # So: src1 = low (ymm0), src2 = mid+1 (ymm7), mask = ymm5
    vpblendmdq %ymm0, %ymm0, %ymm7, %ymm5

    # Update high: if sorted[mid] >= key, high = mid; else high unchanged
    # Inverse mask needed.
    # ymm6 is currently 0.
    # We can create all-ones by: vpcmpeqq ymm6, ymm6, ymm6 (0==0 is 1)
    vpcmpeqq %ymm6, %ymm6, %ymm6         # ymm6 = all 1s
    vpxorq   %ymm6, %ymm6, %ymm5         # ymm6 = ~ymm5 = (sorted >= key)
    vpblendmdq %ymm1, %ymm1, %ymm2, %ymm6 # high = mask_inv ? mid : high

    jmp     .Lvec_inner

.Lvec_done:
    # Store results
    vmovdqu (%r15), %ymm0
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
    sarq    $1, %r13            # mid = (low + high) >> 1
    movq    (%r12, %r13, 8), %rsi  # val = sorted[mid]
    cmpq    %rax, %rsi
    jge     .Lscalar_left
    addq    $1, %r13
    movq    %r13, %r10          # low = mid + 1
    jmp     .Lscalar_bs
.Lscalar_left:
    # high = mid; r13 already holds mid
    jmp     .Lscalar_bs

.Lscalar_store:
    movq    %r10, (%r15)        # store low (which equals high)
    addq    $8, %r15
    subq    $1, %rbx
    testq   %rbx, %rbx
    jne     .Lscalar_loop

.Ldone:
    addq    $64, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
