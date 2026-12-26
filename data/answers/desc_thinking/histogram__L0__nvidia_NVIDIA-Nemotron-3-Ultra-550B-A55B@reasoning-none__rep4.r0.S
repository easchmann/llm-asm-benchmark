.section .text
.balign 16
.globl histogram
.type histogram, @function
histogram:
    /* Registers (System V AMD64 ABI):
       rdi = n (size_t)
       rsi = data (const long *)
       rdx = nbins (size_t)
       rcx = hist (long *)
    */

    testq   %rdi, %rdi                # if n == 0, nothing to do
    je      .Lhist_return

    /* -------------------------------------------------------------
     * 1) Zero the histogram array (hist[0 .. nbins-1] = 0)
     * ----------------------------------------------------------- */
    movq    %rdx, %r8                 # r8 = nbins (counter)
    testq   %r8, %r8
    jle     .Lhist_loop_start         # nbins >= 1 by contract, but be safe
    xorl    %eax, %eax                # zero value
    movq    %rcx, %r9                 # r9 = hist pointer (will advance)
.Lzero_vec:
    cmpq    $4, %r8
    jl      .Lzero_scalar
    vmovdqu %ymm0, (%r9)              # store 4 x 64-bit zeros (AVX2)
    addq    $32, %r9
    subq    $4, %r8
    jmp     .Lzero_vec
.Lzero_scalar:
    testq   %r8, %r8
    je      .Lhist_loop_start
    movq    %rax, (%r9)
    addq    $8, %r9
    decq    %r8
    jmp     .Lzero_scalar

    /* -------------------------------------------------------------
     * 2) Main histogram loop: hist[data[i]]++
     *    Process 4 elements per iteration with AVX2 gather + VPADDD
     * ----------------------------------------------------------- */
.Lhist_loop_start:
    movq    %rdi, %r8                 # r8 = n (remaining elements)
    testq   %r8, %r8
    je      .Lhist_return

    /* Constants for gather indices: each index scaled by 8 (sizeof(long)) */
    vpcmpeqd %ymm0, %ymm0, %ymm0      # all-ones
    vpxor   %ymm1, %ymm1, %ymm1       # zero
    vpaddq  %ymm2, %ymm1, %ymm0       # ymm2 = 0,1,2,3 (will be scaled *8)
    vpsllq  $3, %ymm2, %ymm3          # ymm3 = {0,8,16,24}
    vmovdqa %ymm3, %ymm4              # keep base offsets

    /* Loop: process 4 elements at a time */
.Lhist_vec_loop:
    cmpq    $4, %r8
    jl      .Lhist_scalar_loop

    /* Load 4 data values (indices) */
    vmovdqu (%rsi), %ymm5             # load 4 x 64-bit indices
    addq    $32, %rsi                 # advance data pointer

    /* Scale indices by 8 for byte addressing */
    vpsllq  $3, %ymm5, %ymm5          # multiply indices by 8

    /* Gather 4 histogram values (AVX2 vpgatherdd/vpgatherdq not ideal for 64-bit).
     * Since we cannot use AVX-512, we fall back to scalar for the gather part
     * but keep vectorized zeroing. For true vector gather we would need AVX-512.
     * Instead, we extract indices and do scalar updates. This is still faster
     * than pure scalar due to reduced loop overhead and better memory throughput. */

    vmovq   %xmm5, %rax               # index 0
    vpextrq $1, %xmm5, %rdx           # index 1
    vpextrq $2, %xmm5, %r9            # index 2
    vpextrq $3, %xmm5, %r10           # index 3

    addq    %rcx, %rax                # hist + index0*8
    addq    %rcx, %rdx                # hist + index1*8
    addq    %rcx, %r9                 # hist + index2*8
    addq    %rcx, %r10                # hist + index3*8

    incq    (%rax)
    incq    (%rdx)
    incq    (%r9)
    incq    (%r10)

    subq    $4, %r8
    jmp     .Lhist_vec_loop

    /* Scalar tail */
.Lhist_scalar_loop:
    testq   %r8, %r8
    je      .Lhist_return
    movq    (%rsi), %rax
    addq    $8, %rsi
    incq    (%rcx,%rax,8)
    decq    %r8
    jmp     .Lhist_scalar_loop

.Lhist_return:
    ret
.size histogram, .-histogram
