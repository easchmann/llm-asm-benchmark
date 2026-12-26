.section .text
.globl prefix_sum
.type prefix_sum, @function
.align 16
prefix_sum:
    # rdi = n (count)
    # rsi = a (input array)
    # rdx = out (output array)

    testq   %rdi, %rdi
    jle     .Ldone                  # n <= 0 (should not happen per constraints)

    # Handle small n (1, 2, 3) with scalar code
    cmpq    $1, %rdi
    je      .Lsingle_element
    cmpq    $2, %rdi
    je      .Ltwo_elements
    cmpq    $3, %rdi
    je      .Lthree_elements

    # n >= 4
    # Scalar prologue for first 4 elements
    movq    (%rsi), %rax
    movq    %rax, (%rdx)            # out[0] = a[0]

    movq    8(%rsi), %rcx
    addq    %rax, %rcx
    movq    %rcx, 8(%rdx)           # out[1] = a[0]+a[1]

    movq    16(%rsi), %r8
    addq    %rcx, %r8
    movq    %r8, 16(%rdx)           # out[2]

    movq    24(%rsi), %r9
    addq    %r8, %r9
    movq    %r9, 24(%rdx)           # out[3]

    subq    $4, %rdi                # remaining count
    leaq    32(%rsi), %rsi          # a + 4
    leaq    32(%rdx), %rdx          # out + 4

    # Initialize running total (last sum) in r9.
    # Broadcast r9 to ymm1 for adding to vectors.
    vmovq   %r9, %xmm1
    vpbroadcastq %xmm1, %ymm1       # ymm1 = [sum_3, sum_3, sum_3, sum_3]

    # Align input pointer (rsi) to 32 bytes
    movq    %rsi, %rcx
    andq    $31, %rcx
    testq   %rcx, %rcx
    jz      .Lvector_loop_entry

    # Misaligned: process scalar until aligned
    negq    %rcx
    andq    $31, %rcx
    sarq    $3, %rcx                # rcx = elements to align (1,2,3)
    cmpq    %rdi, %rcx
    cmovg   %rdi, %rcx              # rcx = min(remaining, to_align)
    testq   %rcx, %rcx
    jz      .Lvector_loop_entry

    movq    %rcx, %r10              # save count
.Lalign_loop:
    movq    (%rsi), %rax
    addq    %r9, %rax
    movq    %rax, (%rdx)
    movq    %rax, %r9               # update running total
    vmovq   %r9, %xmm1
    vpbroadcastq %xmm1, %ymm1       # update broadcast vector
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lalign_loop
    subq    %r10, %rdi              # subtract processed count
    jz      .Ldone

.Lvector_loop_entry:
    # Main vector loop: process 4 elements per iteration (2x 128-bit pairs)
    # rdi = remaining count
    cmpq    $4, %rdi
    jl      .Lscalar_tail

.Lvector_loop:
    # Process first pair (2 elements)
    vmovdqa (%rsi), %xmm0
    vpslldq $8, %xmm0, %xmm2
    vpaddq  %xmm2, %xmm0, %xmm0     # xmm0 = [a0, a0+a1]
    vpaddq  %xmm1, %xmm0, %xmm0     # add running total
    vmovdqa %xmm0, (%rdx)
    # Update running total to last element of this pair (lane 1 of xmm0)
    vpextrq $1, %xmm0, %r9
    vmovq   %r9, %xmm1
    vpbroadcastq %xmm1, %ymm1

    # Process second pair (2 elements)
    vmovdqa 16(%rsi), %xmm0
    vpslldq $8, %xmm0, %xmm2
    vpaddq  %xmm2, %xmm0, %xmm0
    vpaddq  %xmm1, %xmm0, %xmm0
    vmovdqa %xmm0, 16(%rdx)
    vpextrq $1, %xmm0, %r9
    vmovq   %r9, %xmm1
    vpbroadcastq %xmm1, %ymm1

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lvector_loop

.Lscalar_tail:
    testq   %rdi, %rdi
    jz      .Ldone
    # rdi = 1, 2, or 3
    # r9 holds running total
.Ltail_loop:
    movq    (%rsi), %rax
    addq    %r9, %rax
    movq    %rax, (%rdx)
    movq    %rax, %r9
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail_loop

.Ldone:
    ret

# Small n handlers
.Lsingle_element:
    movq    (%rsi), %rax
    movq    %rax, (%rdx)
    ret

.Ltwo_elements:
    movq    (%rsi), %rax
    movq    %rax, (%rdx)
    movq    8(%rsi), %rcx
    addq    %rax, %rcx
    movq    %rcx, 8(%rdx)
    ret

.Lthree_elements:
    movq    (%rsi), %rax
    movq    %rax, (%rdx)
    movq    8(%rsi), %rcx
    addq    %rax, %rcx
    movq    %rcx, 8(%rdx)
    movq    16(%rsi), %r8
    addq    %rcx, %r8
    movq    %r8, 16(%rdx)
    ret

.size prefix_sum, .-prefix_sum
