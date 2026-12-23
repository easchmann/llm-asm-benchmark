# ---------------------------------------------------------------------------
# prefix_sum -- inclusive prefix (running) sum of a 64-bit integer array.
#
# void prefix_sum(long n, const long *a, long *out)
#
#   System V x86-64 (Linux), GNU as, AT&T syntax:
#       rdi = n   (element count, n >= 1)
#       rsi = a   (input,  n elements of 64-bit long, read-only)
#       rdx = out (output, n elements of 64-bit long, no overlap with a)
#
#   Result:  out[i] = a[0] + a[1] + ... + a[i]   (wrap-around 64-bit math)
#
# Method:
#   * Main loop processes 4 elements per iteration with AVX2:
#       the 4 loaded lanes are scanned with a Hillis-Steele scan
#         step 1: x += [0,   x0, x1, x2 ]
#         step 2: x += [0,    0, x0, x1 ]    (x after step 1)
#     then the running carry (sum of all previous blocks, kept as a
#     broadcast vector in ymm0) is added, the block is stored, and the
#     last lane becomes the new broadcast carry.
#   * The final 0..3 elements are finished with a scalar loop.
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl prefix_sum
        .type  prefix_sum, @function

prefix_sum:
        leaq    (%rsi,%rdi,8), %r9          # r9 = one-past-the-end byte pointer of a
        vpxor   %ymm0, %ymm0, %ymm0         # ymm0 = running carry, broadcast, starts at 0
        vpxor   %ymm3, %ymm3, %ymm3         # ymm3 = zero vector (used by blends)

.Lvector_loop:
        movq    %r9, %rcx
        subq    %rsi, %rcx                  # bytes remaining
        cmpq    $32, %rcx
        jb      .Ltail                      # fewer than 4 elements left -> scalar tail

        vmovdqu (%rsi), %ymm1               # x  = [a0,         a1,          a2,          a3          ]
        vpermq  $0x90, %ymm1, %ymm2         # p  = [ a0,        a0,          a1,          a2          ]
        vpblendd $0x03, %ymm3, %ymm2, %ymm2 # s1 = [ 0,         a0,          a1,          a2          ]
        vpaddq  %ymm2, %ymm1, %ymm1         # x  = [a0,         a0+a1,       a1+a2,       a2+a3       ]
        vpermq  $0x40, %ymm1, %ymm2         # p  = [ x1[0],     x1[0],       x1[0],       x1[1]       ]
        vpblendd $0x0f, %ymm3, %ymm2, %ymm2 # s2 = [ 0,         0,           x1[0],       x1[1]       ]
        vpaddq  %ymm2, %ymm1, %ymm1         # x  = [a0,         a0+a1,       a0+a1+a2,    a0+a1+a2+a3 ]

        vpaddq  %ymm0, %ymm1, %ymm1         # add carry of all previous blocks to every lane
        vmovdqu %ymm1, (%rdx)               # store out[i .. i+3]
        vpermq  $0xff, %ymm1, %ymm0         # new carry = broadcast of lane 3

        addq    $32, %rsi
        addq    $32, %rdx
        jmp     .Lvector_loop

.Ltail:                                     # last 0..3 elements, scalar
        vmovq   %xmm0, %r8                  # r8 = running sum of the processed prefix
.Ltail_loop:
        cmpq    %r9, %rsi
        jae     .Ldone
        movq    (%rsi), %rcx                # load a[i]
        addq    %rcx, %r8                   # running sum += a[i]
        movq    %r8, (%rdx)                 # out[i] = running sum
        addq    $8, %rsi
        addq    $8, %rdx
        jmp     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size prefix_sum, .-prefix_sum
