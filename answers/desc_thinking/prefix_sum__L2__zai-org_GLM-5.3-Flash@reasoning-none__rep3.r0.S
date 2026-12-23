/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI:
 *     %rdi = n, %rsi = a, %rdx = out
 *
 * Computes out[i] = a[0] + a[1] + ... + a[i]  (inclusive prefix sum,
 * 64-bit two's-complement wrap-around, matching scalar ADD).
 *
 * Strategy:
 *   AVX2 loop over blocks of 4 int64.  The block's inclusive scan is
 *   computed with two Hillis-Steele "shift-and-add" doubling steps:
 *        s1 = v + z1,  z1 = [ 0,  a0,  a1,  a2 ]      (shift 1, lane0 zeroed)
 *        s2 = s1 + z2, z2 = [ 0,   0, s1[0], s1[1] ]  (shift 2, lanes 0,1 zeroed)
 *   giving s2 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3].
 *   A running carry (sum of all preceding elements) broadcast in %ymm3
 *   is added to every block; the new carry is the block's last result.
 *   The remaining n % 4 elements are done with a scalar loop.
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function

prefix_sum:
        /* scalar running carry for the tail loop, starts at 0 */
        xor     %eax, %eax

        /* split n: %r9 = n / 4 full blocks, %rdi = n % 4 tail elements */
        mov     %rdi, %r9
        shr     $2, %r9
        and     $3, %edi

        /* %ymm4 = zero (blend partner), %ymm3 = carry broadcast vector (0) */
        vpxor   %xmm4, %xmm4, %xmm4
        vpxor   %xmm3, %xmm3, %xmm3

        test    %r9, %r9
        jz      .Ltail

.Lblock:
        vmovdqu  (%rsi), %ymm0                # v = [a0, a1, a2, a3]

        vpermq   $0x90, %ymm0, %ymm1          # t1 = [a0, a0, a1, a2]
        vpblendd $0xFC, %ymm1, %ymm4, %ymm1   # z1 = [ 0, a0, a1, a2 ]
        vpaddq   %ymm1, %ymm0, %ymm0          # s1 = [a0, a0+a1, a1+a2, a2+a3]

        vpermq   $0x44, %ymm0, %ymm1          # t2 = [s10, s11, s10, s11]
        vpblendd $0xF0, %ymm1, %ymm4, %ymm1   # z2 = [ 0,  0,  s10,  s11 ]
        vpaddq   %ymm1, %ymm0, %ymm0          # s2 = inclusive scan of block

        vpaddq   %ymm3, %ymm0, %ymm0          # o = s2 + running carry
        vpermq   $0xFF, %ymm0, %ymm3          # new carry = broadcast(o[3])
        vmovdqu  %ymm0, (%rdx)

        add      $32, %rsi
        add      $32, %rdx
        sub      $1, %r9
        jne      .Lblock

        /* scalar carry for the tail = grand total after last full block */
        vmovq    %xmm3, %rax

.Ltail:
        test     %rdi, %rdi
        jz       .Ldone
.Ltail_loop:
        add      (%rsi), %rax                 # carry += a[i]
        mov      %rax, (%rdx)                 # out[i] = carry
        add      $8, %rsi
        add      $8, %rdx
        dec      %rdi
        jne      .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size    prefix_sum, .-prefix_sum

        .section .note.GNU-stack, "", @progbits
