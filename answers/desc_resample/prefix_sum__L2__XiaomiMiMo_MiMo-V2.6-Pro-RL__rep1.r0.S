    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .align  16

prefix_sum:
    # System V AMD64 ABI: n = %rdi, a = %rsi, out = %rdx
    # out[i] = a[0] + a[1] + ... + a[i]     (0 <= i < n)
    #
    # Main loop: chunks of 16 elements (4 x 4 x 64-bit vectors).
    # Each 4-element vector is turned into its internal inclusive
    # prefix with a small shuffle/add tree; the running total
    # (kept broadcast in %ymm7) is added to every element of the
    # chunk.  The carried dependency through the loop is only
    # 3 dependent adds per 16 elements.
    # A scalar loop finishes the remainder (< 16 elements).
    #
    # Uses AVX2 only, no calls, no stack usage.

    vxorps   %ymm7, %ymm7, %ymm7        # carry = 0, broadcast in all lanes
    xorl     %ecx, %ecx                  # i = 0
    movq     %rdi, %r11
    subq     $16, %r11                   # last valid chunk start index (n-16)

    .align  16
.Lchunk_test:
    cmpq     %r11, %rcx
    jg       .Lchunk_end

.Lchunk_loop:
    # ---------------- load 16 elements -------------------------
    vmovdqu  (%rsi,%rcx,8),   %ymm0
    vmovdqu  32(%rsi,%rcx,8), %ymm1
    vmovdqu  64(%rsi,%rcx,8), %ymm2
    vmovdqu  96(%rsi,%rcx,8), %ymm3

    # ------- inclusive prefix inside each 4-element vector -----
    #  vpsllq     : shift left by one element inside each 128-bit lane
    #  vpaddq     : [x0, x0+x1, x2, x2+x3]
    #  vperm2i128 : [0, 0, x0, x0+x1]   (shift up two elements)
    #  vpaddq     : [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
    vpsllq      $8, %ymm0, %ymm4
    vpaddq      %ymm4, %ymm0, %ymm0
    vperm2i128  $0x08, %ymm0, %ymm0, %ymm4
    vpaddq      %ymm4, %ymm0, %ymm0          # P0

    vpsllq      $8, %ymm1, %ymm4
    vpaddq      %ymm4, %ymm1, %ymm1
    vperm2i128  $0x08, %ymm1, %ymm1, %ymm4
    vpaddq      %ymm4, %ymm1, %ymm1          # P1

    vpsllq      $8, %ymm2, %ymm4
    vpaddq      %ymm4, %ymm2, %ymm2
    vperm2i128  $0x08, %ymm2, %ymm2, %ymm4
    vpaddq      %ymm4, %ymm2, %ymm2          # P2

    vpsllq      $8, %ymm3, %ymm4
    vpaddq      %ymm4, %ymm3, %ymm3
    vperm2i128  $0x08, %ymm3, %ymm3, %ymm4
    vpaddq      %ymm4, %ymm3, %ymm3          # P3

    # ------- totals of the four vectors (broadcast) -----------
    #   s_i = P_i's last lane = sum of the four elements of vector i
    vpermq      $0xFF, %ymm0, %ymm8          # s0
    vpermq      $0xFF, %ymm1, %ymm9          # s1
    vpermq      $0xFF, %ymm2, %ymm10         # s2
    vpermq      $0xFF, %ymm3, %ymm11         # s3

    # ------- running carries for vectors 1..3 of this chunk ---
    vpaddq      %ymm7,  %ymm8,  %ymm12       # o1 = C + s0
    vpaddq      %ymm12, %ymm9,  %ymm13       # o2 = C + s0 + s1
    vpaddq      %ymm13, %ymm10, %ymm14       # o3 = C + s0 + s1 + s2

    # ------- write the results --------------------------------
    vpaddq      %ymm7,  %ymm0, %ymm0
    vmovdqu     %ymm0, (%rdx,%rcx,8)
    vpaddq      %ymm12, %ymm1, %ymm1
    vmovdqu     %ymm1, 32(%rdx,%rcx,8)
    vpaddq      %ymm13, %ymm2, %ymm2
    vmovdqu     %ymm2, 64(%rdx,%rcx,8)
    vpaddq      %ymm14, %ymm3, %ymm3
    vmovdqu     %ymm3, 96(%rdx,%rcx,8)

    # ------- new carry = old carry + total of this chunk -------
    vpaddq      %ymm14, %ymm11, %ymm7

    addq     $16, %rcx
    cmpq     %r11, %rcx
    jle      .Lchunk_loop

.Lchunk_end:
    # scalar carry = low lane of the broadcast carry register
    vmovq    %xmm7, %rax

    cmpq     %rdi, %rcx
    jge      .Ldone

    .align  16
.Ltail_loop:
    movq     (%rsi,%rcx,8), %r8
    addq     %r8, %rax
    movq     %rax, (%rdx,%rcx,8)
    incq     %rcx
    cmpq     %rdi, %rcx
    jl       .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, .-prefix_sum
