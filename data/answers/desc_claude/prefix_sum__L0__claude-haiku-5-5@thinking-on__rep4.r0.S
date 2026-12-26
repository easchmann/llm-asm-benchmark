/* prefix_sum: out[i] = a[0] + ... + a[i]
 * void prefix_sum(long n, const long *a, long *out)
 * System V AMD64 ABI: rdi = n, rsi = a, rdx = out
 * SSE2 main loop (2 elements per iteration) plus scalar tail.
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    xorl    %ecx, %ecx              # i = 0
    pxor    %xmm0, %xmm0            # carry (running sum s), broadcast in both lanes

    # r8 = n - 1; vector loop runs while i < n - 1 (i.e. i + 2 <= n)
    movq    %rdi, %r8
    subq    $1, %r8
    cmpq    %r8, %rcx
    jge     .Ltail_setup

.Lvec_loop:
    movdqu  (%rsi,%rcx,8), %xmm1    # xmm1 = [a[i], a[i+1]]
    movdqa  %xmm1, %xmm2
    pslldq  $8, %xmm2               # xmm2 = [0, a[i]]
    paddq   %xmm2, %xmm1            # xmm1 = [a[i], a[i] + a[i+1]]
    paddq   %xmm0, %xmm1            # add carry to both lanes
    movdqu  %xmm1, (%rdx,%rcx,8)    # store out[i], out[i+1]
    pshufd  $0xEE, %xmm1, %xmm0     # broadcast high qword (new carry) to both lanes
    addq    $2, %rcx
    cmpq    %r8, %rcx
    jl      .Lvec_loop

.Ltail_setup:
    movq    %xmm0, %rax             # rax = running sum s

.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ldone
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    addq    $1, %rcx
    jmp     .Ltail

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
