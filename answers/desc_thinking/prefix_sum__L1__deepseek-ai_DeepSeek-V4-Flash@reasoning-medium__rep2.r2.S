    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl    %r10d, %r10d         # prev_total = 0
    mov     %rdi, %rcx           # rcx = n
    shr     $1, %rcx             # rcx = number of pairs
    mov     %rdi, %r8
    and     $1, %r8              # r8 = n & 1 (remainder)
    xor     %r9, %r9             # offset = 0

    test    %rcx, %rcx
    jz      .Ltail

.Lpair_loop:
    # Load a[i], a[i+1] into xmm1 as [a[i+1], a[i]]
    movdqu  (%rsi,%r9), %xmm1

    # Compute prefix within the pair:
    # shifted = [a[i], 0], add to original => [a[i]+a[i+1], a[i]]
    movdqa  %xmm1, %xmm2
    pslldq  $8, %xmm2
    paddq   %xmm1, %xmm2

    # Broadcast prev_total
    movq    %r10, %xmm0
    punpcklqdq %xmm0, %xmm0

    # Add prev_total: xmm2 = [prev_total+a[i]+a[i+1], prev_total+a[i]]
    paddq   %xmm0, %xmm2

    # Store, low qword is out[i], high qword is out[i+1]
    movdqu  %xmm2, (%rdx,%r9)

    # Update prev_total = high qword of xmm2
    pshufd  $0x4e, %xmm2, %xmm0
    movq    %xmm0, %r10

    add     $16, %r9
    dec     %rcx
    jnz     .Lpair_loop

.Ltail:
    test    %r8, %r8
    jz      .Ldone
    movq    (%rsi,%r9), %rax
    add     %r10, %rax
    movq    %rax, (%rdx,%r9)

.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum
