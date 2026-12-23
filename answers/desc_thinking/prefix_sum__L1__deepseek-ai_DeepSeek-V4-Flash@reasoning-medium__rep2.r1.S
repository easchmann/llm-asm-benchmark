    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl    %r10d, %r10d         # prev_total = 0 (r10)
    mov     %rdi, %rcx           # rcx = n
    shr     $1, %rcx             # rcx = number of pairs (n/2)
    mov     %rdi, %r8            # r8 = n & 1 (remainder)
    and     $1, %r8
    test    %rcx, %rcx
    jz      .Ltail               # if no pairs, go to tail

    xor     %r9, %r9             # offset = 0

.Lpair_loop:
    # Load 2 longs from a[offset] into %xmm1
    movdqu  (%rsi,%r9), %xmm1

    # Compute prefix within the pair: [a0, a0+a1]
    movdqa  %xmm1, %xmm2         # copy to xmm2
    pslldq  $8, %xmm2            # xmm2 = [0, a0]
    paddq   %xmm1, %xmm2         # xmm2 = [a0, a0+a1]

    # Broadcast prev_total to both lanes
    movq    %r10, %xmm0          # xmm0 = [prev_total, garbage]
    punpcklqdq %xmm0, %xmm0      # xmm0 = [prev_total, prev_total]

    # Add prev_total to the prefix
    paddq   %xmm0, %xmm2         # xmm2 = [prev_total+a0, prev_total+a0+a1]

    # Store result to out[offset]
    movdqu  %xmm2, (%rdx,%r9)

    # Update prev_total = high lane of %xmm2 (i.e., total sum of processed elements so far)
    pshufd  $0x4e, %xmm2, %xmm0  # swap low/high -> low now holds the new total
    movq    %xmm0, %r10

    add     $16, %r9             # offset += 2 * sizeof(long)
    dec     %rcx
    jnz     .Lpair_loop

.Ltail:
    test    %r8, %r8
    jz      .Ldone               # remainder == 0, done

    # Handle the last odd element
    # offset already points to the last element (since pairs processed before)
    movq    (%rsi,%r9), %rax
    add     %r10, %rax
    movq    %rax, (%rdx,%r9)

.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum
