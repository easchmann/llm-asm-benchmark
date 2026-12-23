/* prefix_sum.S - inclusive prefix sum of 64-bit integers
 * 
 * void prefix_sum(long n, const long *a, long *out);
 * 
 * Computes out[i] = sum_{j=0}^{i} a[j] for 0 <= i < n.
 * n >= 1, a and out do not overlap.
 */
.section .text
.globl prefix_sum
.type prefix_sum, @function
.align 16

prefix_sum:
    /* Registers (System V AMD64):
     *   RDI = n (number of elements)
     *   RSI = a (input array)
     *   RDX = out (output array)
     *   RAX = running sum (scalar accumulator), init 0
     *   RCX = loop counter for vector iterations (n/2)
     *   R8  = remainder flag (n & 1)
     *   XMM0, XMM1, XMM2 = vector temporaries
     */

    xorq    %rax, %rax            # running sum = 0
    movq    %rdi, %rcx            # RCX = n
    shrq    $1, %rcx              # RCX = n/2 (number of 2-element chunks)
    testq   $1, %rdi              # check low bit of n
    setne   %r8b                  # R8 = 1 if n odd, else 0
    testq   %rcx, %rcx            # any vector iterations?
    jz      .Ltail                # if n==1, skip vector loop

    .align 16
.Lvec_loop:
    vmovdqu (%rsi), %xmm0         # load 2 longs (16 bytes) from a
    vpslldq $8, %xmm0, %xmm1      # shift left by 8 bytes -> [0, a0]
    vpaddq  %xmm1, %xmm0, %xmm0   # inclusive prefix of chunk -> [a0, a0+a1]

    movq    %rax, %xmm2           # move running sum to low 64 bits of XMM2
    vpunpcklqdq %xmm2, %xmm2, %xmm2  # broadcast to both lanes -> [run, run]
    vpaddq  %xmm2, %xmm0, %xmm0   # add running sum

    vmovdqu %xmm0, (%rdx)         # store 2 results to out
    pextrq  $1, %xmm0, %rax       # extract second element (new running sum)

    addq    $16, %rsi             # advance input pointer
    addq    $16, %rdx             # advance output pointer
    decq    %rcx
    jnz     .Lvec_loop

.Ltail:
    testb   %r8b, %r8b            # remainder element?
    jz      .Ldone
    movq    (%rsi), %rcx          # load last element
    addq    %rcx, %rax            # running sum += last element
    movq    %rax, (%rdx)          # store final prefix sum

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
