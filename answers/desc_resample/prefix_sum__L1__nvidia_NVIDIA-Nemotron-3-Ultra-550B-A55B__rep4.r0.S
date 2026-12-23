.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # Use rcx for vector loop count (n/4), r8 for remainder (n%4)
    mov     %rdi, %rcx
    shr     $2, %rcx                # rcx = n / 4
    mov     %rdi, %r8
    and     $3, %r8                 # r8 = n % 4

    # Vector registers: ymm2 = running sum (broadcast), ymm3 = zero
    vpxor   %ymm2, %ymm2, %ymm2     # running sum = 0
    vpxor   %ymm3, %ymm3, %ymm3     # zero constant

    test    %rcx, %rcx
    jz      .Lscalar_start

    .p2align 4
.Lvector_loop:
    # Load 4 elements (32 bytes)
    vmovdqu (%rsi), %ymm0

    # Inclusive prefix sum of 4 elements in %ymm0 -> %ymm1
    vmovdqa %ymm0, %ymm1
    vpalignr $8, %ymm3, %ymm1, %ymm4   # shift right 8 bytes per lane: [0, a0, 0, a2]
    vpaddq  %ymm4, %ymm1, %ymm1        # [a0, a0+a1, a2, a2+a3]

    # Broadcast the last element of the low lane (a0+a1) to the high lane
    vextracti128 $0, %ymm1, %xmm4      # low lane: [a0, a0+a1]
    vshufpd   $3, %xmm4, %xmm4, %xmm4  # broadcast second qword: [a0+a1, a0+a1]
    vinserti128 $1, %xmm4, %ymm3, %ymm4 # insert into high lane: [0,0, a0+a1, a0+a1]
    vpaddq  %ymm4, %ymm1, %ymm1        # [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add running sum (broadcast in %ymm2)
    vpaddq  %ymm2, %ymm1, %ymm0        # %ymm0 = result chunk

    # Store result
    vmovdqu %ymm0, (%rdx)

    # Update running sum: broadcast last element of result
    vextracti128 $1, %ymm0, %xmm4      # high lane of result
    vshufpd   $3, %xmm4, %xmm4, %xmm4  # broadcast last element
    vbroadcasti128 %xmm4, %ymm2        # ymm2 = [s,s,s,s]

    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvector_loop

.Lscalar_start:
    # Extract scalar running sum from vector register
    vmovq   %xmm2, %rax

    test    %r8, %r8
    jz      .Ldone

.Lscalar_loop:
    mov     (%rsi), %r9
    add     %r9, %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     .Lscalar_loop

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
