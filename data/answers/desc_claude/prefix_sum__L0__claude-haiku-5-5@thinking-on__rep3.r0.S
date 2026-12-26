/* prefix_sum: out[i] = a[0] + ... + a[i]
 *
 * void prefix_sum(long n, const long *a, long *out);
 *   %rdi = n, %rsi = a, %rdx = out
 *
 * Uses SSE2 only. Processes two 64-bit elements per iteration, then
 * handles an odd trailing element with scalar code.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function

prefix_sum:
        pxor    %xmm2, %xmm2            # xmm2 = running sum, broadcast in both lanes (s = 0)
        xorl    %ecx, %ecx              # i = 0
        movq    %rdi, %r8
        andq    $-2, %r8                # r8 = n rounded down to an even count

        jmp     .Lvec_check

.Lvec:
        movdqu  (%rsi,%rcx,8), %xmm0    # xmm0 = [a0, a1]
        movdqa  %xmm0, %xmm1
        pslldq  $8, %xmm1               # xmm1 = [0, a0]
        paddq   %xmm1, %xmm0            # xmm0 = [a0, a0+a1]   (in-register prefix)
        paddq   %xmm2, %xmm0            # xmm0 += s            (add carry-in)
        movdqu  %xmm0, (%rdx,%rcx,8)    # out[i], out[i+1]
        pshufd  $0xEE, %xmm0, %xmm2     # broadcast high lane (new running sum) to both lanes
        addq    $2, %rcx

.Lvec_check:
        cmpq    %r8, %rcx
        jb      .Lvec

        cmpq    %rdi, %rcx              # any element left over?
        jae     .Ldone

        movq    %xmm2, %rax             # s = running sum
        addq    (%rsi,%rcx,8), %rax     # s += a[i]
        movq    %rax, (%rdx,%rcx,8)     # out[i] = s

.Ldone:
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
