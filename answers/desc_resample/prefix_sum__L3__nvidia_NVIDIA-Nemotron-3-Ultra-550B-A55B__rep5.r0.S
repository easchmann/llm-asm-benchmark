.section .text
.global prefix_sum
.type prefix_sum, @function
.align 16

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # r8  = running sum (scalar)
    # r9  = vector loop count (n/4)
    # r10 = temporary for chunk sum
    # r11 = remainder count (n%4)
    # xmm0-xmm3 = vector temporaries

    xor     %r8, %r8                # running_sum = 0
    mov     %rdi, %r9
    shr     $2, %r9                 # r9 = n / 4
    mov     %rdi, %r11
    and     $3, %r11                # r11 = n % 4

    test    %r9, %r9
    jz      .Lremainder

.Lvector_loop:
    # Load 4 elements (32 bytes) from a
    vmovdqu (%rsi), %ymm0

    # Split into two 128-bit lanes
    vextracti128 $0, %ymm0, %xmm1   # low lane  [a0, a1]
    vextracti128 $1, %ymm0, %xmm2   # high lane [a2, a3]

    # Inclusive prefix sum on low lane (2 elements)
    vpsrldq $8, %xmm1, %xmm3        # xmm3 = [0, a0]
    vpaddq  %xmm3, %xmm1, %xmm1     # xmm1 = [a0, a0+a1]

    # Inclusive prefix sum on high lane
    vpsrldq $8, %xmm2, %xmm3        # xmm3 = [0, a2]
    vpaddq  %xmm3, %xmm2, %xmm2     # xmm2 = [a2, a2+a3]

    # Combine lanes: add high of low lane (a0+a1) to high lane
    vshufpd $3, %xmm1, %xmm1, %xmm3 # xmm3 = [a0+a1, a0+a1]
    vpaddq  %xmm3, %xmm2, %xmm2     # xmm2 = [a0+a1+a2, a0+a1+a2+a3]

    # Extract total sum of this chunk (high qword of xmm2)
    vpextrq $1, %xmm2, %r10         # r10 = chunk_sum

    # Broadcast running sum to xmm3
    vmovq   %r8, %xmm3
    vpbroadcastq %xmm3, %xmm3       # xmm3 = [running_sum, running_sum]

    # Add running sum to both lanes
    vpaddq  %xmm3, %xmm1, %xmm1
    vpaddq  %xmm3, %xmm2, %xmm2

    # Store results
    vmovdqu %xmm1, (%rdx)
    vmovdqu %xmm2, 16(%rdx)

    # Update running sum and pointers
    add     %r10, %r8
    add     $32, %rsi
    add     $32, %rdx

    dec     %r9
    jnz     .Lvector_loop

.Lremainder:
    test    %r11, %r11
    jz      .Ldone

.Lscalar_loop:
    mov     (%rsi), %rax            # load element
    add     %rax, %r8               # running_sum += element
    mov     %r8, (%rdx)             # store prefix sum
    add     $8, %rsi
    add     $8, %rdx
    dec     %r11
    jnz     .Lscalar_loop

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
