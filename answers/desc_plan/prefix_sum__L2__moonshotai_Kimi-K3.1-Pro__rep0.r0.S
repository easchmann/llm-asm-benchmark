    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # Running prefix sum = 0
    movq    %rdi, %r8
    shrq    $1, %r8                 # Number of complete two-element groups
    jz      .Ltail

    .p2align 4
.Lloop:
    movdqu  (%rsi), %xmm0           # Load a[2k], a[2k+1]
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1               # Lanes: 0, a[2k]
    paddq   %xmm1, %xmm0            # Lanes: a[2k], a[2k]+a[2k+1]

    movq    %rax, %xmm1
    punpcklqdq %xmm1, %xmm1         # Broadcast running sum to both lanes
    paddq   %xmm1, %xmm0            # Add sums from all preceding elements

    movdqu  %xmm0, (%rdx)           # Store both prefix sums

    movdqa  %xmm0, %xmm1
    psrldq  $8, %xmm1
    movq    %xmm1, %rax             # Running sum = second output value

    addq    $16, %rsi
    addq    $16, %rdx
    decq    %r8
    jnz     .Lloop

.Ltail:
    testl   $1, %edi                # Is there one remaining element?
    jz      .Ldone
    movq    (%rsi), %r9
    addq    %rax, %r9
    movq    %r9, (%rdx)

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
