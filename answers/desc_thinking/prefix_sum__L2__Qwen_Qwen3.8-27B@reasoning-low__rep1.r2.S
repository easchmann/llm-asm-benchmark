.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    xorq  %rax, %rax            # running sum = 0

.Lmain:
    cmpq  $4, %rdi
    jl    .Lscalar

    # Load 4 longs as two 128-bit chunks
    vmovdqu (%rsi), %xmm0       # [a, b]
    vmovdqu 16(%rsi), %xmm1     # [c, d]

    # Intra-lane prefix sum for xmm0: [a, b] -> [a, a+b]
    vpsrldq $8, %xmm0, %xmm2    # [0, a]
    vpaddq  %xmm2, %xmm0, %xmm0 # [a, a+b]

    # Intra-lane prefix sum for xmm1: [c, d] -> [c, c+d]
    vpsrldq $8, %xmm1, %xmm2    # [0, c]
    vpaddq  %xmm2, %xmm1, %xmm1 # [c, c+d]

    # Add (a+b) to both lanes of xmm1
    pextrq       $1, %xmm0, %r8 # r8 = a+b
    vmovq        %r8, %xmm2
    vpbroadcastq %xmm2, %xmm2   # [a+b, a+b]
    vpaddq       %xmm2, %xmm1, %xmm1 # [a+b+c, a+b+c+d]

    # Add running sum to every lane
    vmovq        %rax, %xmm3
    vpbroadcastq %xmm3, %xmm3
    vpaddq       %xmm3, %xmm0, %xmm0
    vpaddq       %xmm3, %xmm1, %xmm1

    # Store 4 results
    vmovdqu %xmm0, (%rdx)
    vmovdqu %xmm1, 16(%rdx)

    # Update running sum: extract last element of xmm1 (the 4th element)
    pextrq  $1, %xmm1, %rax

    addq  $32, %rsi
    addq  $32, %rdx
    subq  $4, %rdi
    jmp   .Lmain

.Lscalar:
    testq %rdi, %rdi
    je    .Ldone
.Lscalar_loop:
    movq  (%rsi), %rcx
    addq  %rcx, %rax
    movq  %rax, (%rdx)
    addq  $8, %rsi
    addq  $8, %rdx
    decq  %rdi
    jne   .Lscalar_loop

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
