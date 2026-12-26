/* prefix_sum: void prefix_sum(long n, const long *a, long *out) */
    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    // rdi = n, rsi = a, rdx = out
    xorq    %r8, %r8              // running sum = 0

    // number of complete 4-element blocks
    movq    %rdi, %rax
    shrq    $2, %rax              // rax = n / 4
    testq   %rax, %rax
    jz      .Lscalar_tail         // if no full blocks, go to scalar tail

    // main vectorized loop
    xorq    %rcx, %rcx            // block counter = 0
    movq    %rsi, %r9             // current a pointer
    movq    %rdx, %r10            // current out pointer
    vpxor   %ymm3, %ymm3, %ymm3   // zero vector for blends

.Lvector_loop:
    // load 4 longs: a[i], a[i+1], a[i+2], a[i+3]
    vmovdqu (%r9), %ymm0

    // ---- inclusive prefix sum within the 4‑element block ----
    // Step 1: shift right by 1 lane (with zero fill)
    vpermq  $0x93, %ymm0, %ymm1   // [a3, a0, a1, a2]
    vpblendd $0b0011, %ymm1, %ymm3, %ymm2 // [0, a0, a1, a2]
    vpaddq  %ymm2, %ymm0, %ymm0   // [a0, a0+a1, a1+a2, a2+a3]

    // Step 2: shift right by 2 lanes (with zero fill)
    vpermq  $0x4E, %ymm0, %ymm2   // [a1+a2, a2+a3, a0, a0+a1]
    vpblendd $0b0011, %ymm2, %ymm3, %ymm2 // [0,0, a0, a0+a1]
    vpaddq  %ymm2, %ymm0, %ymm0   // [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    // add the running sum from previous blocks
    vpbroadcastq %r8, %ymm4
    vpaddq  %ymm4, %ymm0, %ymm0   // prefix sum with offset

    // store 4 results
    vmovdqu %ymm0, (%r10)

    // update running sum = last element (lane 3)
    vextracti128 $1, %ymm0, %xmm1 // get lanes 2,3
    vpextrq $1, %xmm1, %r8        // r8 = lane3

    // advance pointers and loop
    addq    $32, %r9
    addq    $32, %r10
    incq    %rcx
    cmpq    %rax, %rcx
    jb      .Lvector_loop

    // fall through to scalar tail (may be zero)
.Lscalar_tail:
    // rcx = number of full blocks processed
    // compute remainder = n & 3
    movq    %rdi, %r11
    andq    $3, %r11
    testq   %r11, %r11
    jz      .Ldone

    // r9 = a + rcx*32, r10 = out + rcx*32
    movq    %rcx, %rax
    shlq    $5, %rax
    leaq    (%rsi,%rax), %r9
    leaq    (%rdx,%rax), %r10

    // scalar loop for remaining elements
    xorq    %rcx, %rcx            // index i = 0
.Lscalar_loop:
    testq   %r11, %r11
    jz      .Ldone
    movq    (%r9,%rcx,8), %rax
    addq    %rax, %r8
    movq    %r8, (%r10,%rcx,8)
    incq    %rcx
    decq    %r11
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
