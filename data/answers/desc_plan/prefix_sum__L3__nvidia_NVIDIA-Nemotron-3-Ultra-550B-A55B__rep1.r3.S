.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Running prefix sum across chunks (caller‑saved, okay to clobber)
    xor     %r8, %r8               # r8 = 0

    # Constant zero vector for vpalignr / vperm2i128
    vpxor   %ymm0, %ymm0, %ymm0    # ymm0 = 0

    # Vector loop: process 4 elements (32 bytes) per iteration
    mov     %rdi, %rcx             # rcx = n
    shr     $2, %rcx               # rcx = n / 4
    test    %rcx, %rcx
    jz      .Lscalar               # skip vector loop if n < 4

.Lvector:
    # Load 4 elements (unaligned)
    vmovdqu (%rsi), %ymm1          # ymm1 = [a0, a1, a2, a3]

    # Lane‑wise inclusive scan (2 elements per 128‑bit lane)
    vpalignr $8, %ymm0, %ymm1, %ymm2  # ymm2 = [0, a0, 0, a2] (per‑lane shift right 1 qword)
    vpaddq  %ymm2, %ymm1, %ymm1       # ymm1 = [a0, a0+a1, a2, a2+a3]

    # Propagate low‑lane sum (element 1 = a0+a1) to high lane
    vextracti128 $0, %ymm1, %xmm3     # xmm3 = low lane [a0, a0+a1]
    vpextrq  $1, %xmm3, %rax          # rax = a0+a1
    vmovq    %rax, %xmm3              # xmm3[63:0] = rax
    vpbroadcastq %xmm3, %ymm3         # ymm3 = [s1, s1, s1, s1]
    vperm2i128 $0x10, %ymm0, %ymm3, %ymm3  # ymm3 = [0, 0, s1, s1] (clear low lane)
    vpaddq   %ymm3, %ymm1, %ymm1      # ymm1 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add running sum from previous chunks (held in r8)
    vmovq    %r8, %xmm3               # xmm3[63:0] = r8
    vpbroadcastq %xmm3, %ymm3         # ymm3 = [r8, r8, r8, r8]
    vpaddq   %ymm3, %ymm1, %ymm1      # add running sum to all 4 lanes

    # Store results (unaligned)
    vmovdqu %ymm1, (%rdx)

    # Update running sum: extract last element (index 3)
    vextracti128 $1, %ymm1, %xmm3     # xmm3 = high lane [sum2, sum3]
    vpextrq  $1, %xmm3, %r8           # r8 = sum3 (new running sum)

    # Advance pointers by 32 bytes (4 elements)
    add     $32, %rsi
    add     $32, %rdx

    dec     %rcx
    jnz     .Lvector

# Scalar cleanup loop for remaining 0‑3 elements
.Lscalar:
    mov     %rdi, %rcx               # rcx = original n
    and     $3, %rcx                 # rcx = n % 4
    test    %rcx, %rcx
    jz      .Lend

.Lscalar_loop:
    mov     (%rsi), %rax             # load next element
    add     %rax, %r8                # running sum += element
    mov     %r8, (%rdx)              # store prefix sum
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Lend:
    ret
