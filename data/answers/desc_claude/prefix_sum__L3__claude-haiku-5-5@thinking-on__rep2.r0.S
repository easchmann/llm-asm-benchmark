/* void prefix_sum(long n, const long *a, long *out)
 * System V AMD64: n in %rdi, a in %rsi, out in %rdx.
 * Uses only SSE2 (baseline x86-64). No calls.
 */

    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    xorl    %ecx, %ecx              # i = 0
    pxor    %xmm1, %xmm1            # carry: running total in both 64-bit lanes
    movq    %rdi, %r8
    andq    $-2, %r8                # r8 = n rounded down to even

    cmpq    %r8, %rcx               # no full pairs?  (signed, so n<=0 is safe)
    jge     .Ltail

.Lpair:
    movdqu  (%rsi,%rcx,8), %xmm0    # xmm0 = [a[i],   a[i+1]]
    movdqa  %xmm0, %xmm2
    pslldq  $8, %xmm2               # xmm2 = [0,      a[i]]
    paddq   %xmm2, %xmm0            # xmm0 = [a[i],   a[i] + a[i+1]]
    paddq   %xmm1, %xmm0            # add carry       = [s[i], s[i+1]]
    movdqu  %xmm0, (%rdx,%rcx,8)    # store out[i], out[i+1]
    pshufd  $0xEE, %xmm0, %xmm1     # broadcast high lane (s[i+1]) to both lanes
    addq    $2, %rcx
    cmpq    %r8, %rcx
    jl      .Lpair

.Ltail:
    cmpq    %rdi, %rcx              # odd element left?
    jge     .Ldone
    movq    %xmm1, %rax             # carry = running total so far
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
