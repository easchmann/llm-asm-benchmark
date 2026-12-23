.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    pxor    %xmm0, %xmm0          # carry = [0, 0]

    movq    %rdi, %rcx
    shrq    $1, %rcx              # number of complete two-element blocks
    jz      .Ltail

.p2align 4
.Lloop:
    movdqu  (%rsi), %xmm1         # [a[i], a[i+1]]
    movdqa  %xmm1, %xmm2
    pslldq  $8, %xmm2             # [0, a[i]]
    paddq   %xmm2, %xmm1          # [a[i], a[i] + a[i+1]]
    paddq   %xmm0, %xmm1          # add the incoming running sum
    movdqu  %xmm1, (%rdx)

    pshufd  $0xee, %xmm1, %xmm0   # replicate the high 64-bit prefix sum

    addq    $16, %rsi
    addq    $16, %rdx
    decq    %rcx
    jnz     .Lloop

.Ltail:
    testq   $1, %rdi
    jz      .Ldone

    movq    %xmm0, %rax
    addq    (%rsi), %rax
    movq    %rax, (%rdx)

.Ldone:
    ret
.size prefix_sum, .-prefix_sum

.section .note.GNU-stack,"",@progbits
