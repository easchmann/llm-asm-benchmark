/* prefix_sum: long prefix sum of an array of 64-bit signed integers.
   void prefix_sum(long n, const long *a, long *out);
   Computes: s = 0; for i = 0..n-1: s += a[i]; out[i] = s;
   Uses AVX2 to process 4 elements per iteration, scalar tail for remainder. */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .p2align 4

prefix_sum:
    # prologue (no callee-saved used)
    movq   %rdi, %rcx          # n
    movq   %rsi, %r8           # a
    movq   %rdx, %r9           # out
    xorl   %r10d, %r10d        # sum = 0

    cmpq   $4, %rcx
    jl     .Lscalar_loop       # if n < 4, scalar only

    # AVX2 loop, 4 elements per iteration
    vpxor  %ymm1, %ymm1, %ymm1 # zero vector, needed for blending

.Lvector_loop:
    cmpq   $4, %rcx
    jl     .Lscalar_loop       # if less than 4 remain, scalar tail

    # load 4 longs from a
    vmovdqu (%r8), %ymm0       # ymm0 = [a0, a1, a2, a3]

    # ---- compute prefix sum within the 4 elements ----
    # step 1: shift left by 1 element: [0, a0, a1, a2]
    vpermq  $0x90, %ymm0, %ymm2    # [a0, a0, a1, a2]
    vpblendq $0b0001, %ymm1, %ymm2, %ymm2  # [0, a0, a1, a2]
    vpaddq  %ymm2, %ymm0, %ymm3    # [a0, a0+a1, a1+a2, a2+a3]

    # step 2: shift left by 2 elements: [0, 0, a0, a0+a1]
    vpermq  $0x40, %ymm3, %ymm4    # [a0,a0,a0,a1] (pre‑blend)
    vpblendq $0b0011, %ymm1, %ymm4, %ymm4  # [0,0,a0,a0+a1]
    vpaddq  %ymm4, %ymm3, %ymm5    # prefix sums → [a0, a0+a1, a0+a1+a2, total]

    # ---- Add the running sum (r10) ----
    vpbroadcastq %r10, %ymm6
    vpaddq  %ymm6, %ymm5, %ymm6    # final result for this chunk

    # store 4 sums
    vmovdqu %ymm6, (%r9)

    # extract the new total sum (last element of ymm6) into r10
    vpermq  $3, %ymm6, %ymm6       # put lane 3 into lane 0
    vmovq   %xmm6, %r10

    # advance pointers and decrease count
    addq    $32, %r8               # 4 * 8 bytes
    addq    $32, %r9
    subq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_loop:
    testq   %rcx, %rcx
    jle     .Ldone

    movq    (%r8), %rax
    addq    %rax, %r10
    movq    %r10, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                   # clear upper halves of YMM registers
    ret

    .size   prefix_sum, .-prefix_sum
