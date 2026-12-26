.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    test    %rdi, %rdi
    jz      .Ldone
    xor     %rax, %rax            # running_sum = 0
    mov     %rdi, %rcx
    shr     $2, %rcx              # rcx = n / 4
    jz      .Lscalar_loop         # if n < 4, skip vector loop

.Lvector_loop:
    vmovdqu (%rsi), %ymm0         # load 4 elements (unaligned)

    # Inclusive scan of 4 elements in %ymm0 -> %ymm1
    vextracti128 $1, %ymm0, %xmm1     # high 2 elements
    vextracti128 $0, %ymm0, %xmm0     # low 2 elements

    # Scan low 2: [a0, a1] -> [a0, a0+a1]
    vmovdqa %xmm0, %xmm2
    vpsrldq $8, %xmm2
    vpaddq %xmm2, %xmm0, %xmm0

    # Scan high 2: [a2, a3] -> [a2, a2+a3]
    vmovdqa %xmm1, %xmm3
    vpsrldq $8, %xmm3
    vpaddq %xmm3, %xmm1, %xmm1

    # Broadcast sum_low (a0+a1) to both lanes of %xmm4
    vpsrldq $8, %xmm0, %xmm4        # %xmm4 = [0, sum_low]
    vshufpd $3, %xmm4, %xmm4, %xmm4 # %xmm4 = [sum_low, sum_low]
    vpaddq %xmm4, %xmm1, %xmm1      # add sum_low to high part

    # Combine low and high into %ymm1
    vinserti128 $0, %xmm0, %ymm0, %ymm1
    vinserti128 $1, %xmm1, %ymm1, %ymm1

    # Add running sum (broadcasted from %rax)
    vpbroadcastq %rax, %ymm2
    vpaddq %ymm2, %ymm1, %ymm1

    # Store result
    vmovdqu %ymm1, (%rdx)

    # Extract last element of %ymm1 to %rax for next iteration
    vextracti128 $1, %ymm1, %xmm2
    vpextrq $1, %xmm2, %rax

    # Advance pointers
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvector_loop

.Lscalar_loop:
    mov     %rdi, %rcx
    and     $3, %rcx                # rcx = n % 4
    jz      .Ldone
.Lscalar_loop_body:
    add     (%rsi), %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop_body

.Ldone:
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
