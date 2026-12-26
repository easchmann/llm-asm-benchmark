.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    testq   %rdi, %rdi
    jz      .Ldone

    xorq    %rax, %rax            # running_sum = 0
    movq    %rdi, %rcx
    shrq    $1, %rcx              # rcx = n/2
    testq   %rcx, %rcx
    jz      .Lodd_check

.Lvector_loop:
    movdqu  (%rsi), %xmm0         # load 2 elements (16 bytes)
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1             # xmm1 = [0, a0]
    paddq   %xmm1, %xmm0          # xmm0 = [a0, a0+a1] (inclusive scan of the pair)

    movhlps %xmm0, %xmm1          # xmm1 low 64 bits = a0+a1
    movq    %xmm1, %r8            # r8 = sum of the two elements

    movq    %rax, %xmm1           # broadcast running_sum
    punpcklqdq %xmm1, %xmm1       # xmm1 = [running_sum, running_sum]
    paddq   %xmm1, %xmm0          # add running_sum to both elements

    movdqu  %xmm0, (%rdx)         # store results

    addq    %r8, %rax             # running_sum += a0+a1
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %rcx
    jnz     .Lvector_loop

.Lodd_check:
    testq   $1, %rdi
    jz      .Ldone

    # process last element (n is odd)
    movq    (%rsi), %r8
    addq    %r8, %rax
    movq    %rax, (%rdx)

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
