.globl prefix_sum
.text

prefix_sum:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments:
    # rdi = n
    # rsi = a
    # rdx = out

    # r8  = current index i
    # r9  = vector_count (n/4)
    # r10 = vector_end_index
    # r11 = running scalar total

    xor %r11, %r11          # total = 0
    xor %r8, %r8            # i = 0

    # vector_count = n / 4
    mov %rdi, %rax
    shr $2, %rax            # rax = n/4
    mov %rax, %r9

    # vector_end = vector_count * 4
    shl $2, %rax
    mov %rax, %r10

    # Tail count = n - vector_end
    mov %rdi, %rbx
    sub %rax, %rbx          # rbx = tail_count (0..3)

    test %r9, %r9
    jz .tail_loop

.vector_loop:
    # Load 4 elements: a[i..i+3]
    vmovdqu (%rsi, %r8, 8), %ymm0

    # Intra-vector prefix sum for 4 elements
    vpslldq $8, %ymm0, %ymm1        # shift by 8 bytes (1 element)
    vpaddq %ymm0, %ymm1, %ymm1      # partial: a0, a0+a1, a2, a3
    vpslldq $16, %ymm1, %ymm2       # shift by 16 bytes (2 elements)
    vpaddq %ymm1, %ymm2, %ymm1      # now: a0, a0+a1, a0+a1+a2, a0+a1+a2+a3

    # Extract block sum (last lane) before adding r11
    vextracti128 $1, %ymm1, %xmm3
    vmovq %xmm3, %r12               # get high 64-bit of xmm3 = lane3
    # Not exact: need lane3 of ymm1. Simpler: extract high lane element 3 using vpextrq
    vpextrq $1, %xmm3, %r12         # second qword of xmm3 is lane3 of ymm1
    add %r12, %r11                  # r11 += block_sum

    # Broadcast scalar total to all lanes
    vpbroadcastq %r11, %ymm3

    # Add running total to prefix sums
    vpaddq %ymm1, %ymm3, %ymm1

    # Store result
    vmovdqu %ymm1, (%rdx, %r8, 8)

    # Advance i by 4
    add $4, %r8
    cmp %r10, %r8
    jl .vector_loop

.tail_loop:
    test %rbx, %rbx
    jz .done

.tail_loop_entry:
    # i = vector_end
    mov %r10, %r8

.tail_loop_iter:
    movq (%rsi, %r8, 8), %rax
    add %rax, %r11
    movq %r11, (%rdx, %r8, 8)
    inc %r8
    dec %rbx
    jnz .tail_loop_iter

.done:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
