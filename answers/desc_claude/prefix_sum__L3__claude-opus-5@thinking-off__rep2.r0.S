    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out

prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rax, %rax          # index i
    xorq    %r8,  %r8           # running sum

    # Vectorized part: process 4 elements at a time using SSE2.
    # For each block of 4 values [x0 x1 x2 x3] compute inclusive prefix
    # sums within the block, then add the running total.
    movq    %rdi, %rcx
    andq    $-4,  %rcx          # number of elements handled by the loop
    jz      .Ltail

.Lloop4:
    movdqu  (%rsi,%rax,8), %xmm0        # [x0, x1]
    movdqu  16(%rsi,%rax,8), %xmm1      # [x2, x3]

    # within-pair prefix sums
    movdqa  %xmm0, %xmm2
    pslldq  $8, %xmm2                   # [0, x0]
    paddq   %xmm2, %xmm0                # [x0, x0+x1]

    movdqa  %xmm1, %xmm3
    pslldq  $8, %xmm3                   # [0, x2]
    paddq   %xmm3, %xmm1                # [x2, x2+x3]

    # broadcast running sum
    movq    %r8, %xmm4
    pshufd  $0x44, %xmm4, %xmm4         # [s, s]

    paddq   %xmm4, %xmm0                # [s+x0, s+x0+x1]

    # add high element of xmm0 (total through x1) to xmm1
    pshufd  $0xee, %xmm0, %xmm5         # [hi, hi]
    paddq   %xmm5, %xmm1

    movdqu  %xmm0, (%rdx,%rax,8)
    movdqu  %xmm1, 16(%rdx,%rax,8)

    # new running sum = high qword of xmm1
    pshufd  $0xee, %xmm1, %xmm5
    movq    %xmm5, %r8

    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone
.Ltail_loop:
    addq    (%rsi,%rax,8), %r8
    movq    %r8, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail_loop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
