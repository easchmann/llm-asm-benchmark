# prefix_sum(long n, const long *a, long *out)
#   rdi = n (>= 1), rsi = a, rdx = out
# Computes out[i] = a[0] + ... + a[i], exclusive of overlap handling
# (a and out never overlap per specification).
#
# Vector strategy (AVX2, 4 int64 per block):
#   Given block v = [a0,a1,a2,a3] and a carry vector cv (broadcast of the
#   runnning total of all previous blocks):
#     t  = perm(v, [3,0,1,2])            = [a3,a0,a1,a2]
#     s1 = v + t                         = [a0+a3, a0+a1, a1+a2, a2+a3]
#     s1 = blend(v, s1, lane0 from v)    = [a0,    a0+a1, a1+a2, a2+a3]
#     p  = perm(s1, [0,0,0,1])           = [a0, a0, a0, a0+a1]
#     s2 = s1 + p                        = [x,   x,     a0+a1+a2, total]
#     w  = blend(s1, s2, lanes0,1 from s1)
#                                       = [a0, a0+a1, a0+a1+a2, total]
#     w += cv                            (adds carry to every lane)
#     store w
#     cv = broadcast(w lane 3)           (new running total)
#
# Remaining n & 3 elements are handled with a scalar loop using the final
# carry extracted from the carry vector.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .p2align 4
prefix_sum:
    # r8 = n / 4   (number of full 4-element blocks)
    movq    %rdi, %r8
    shrq    $2, %r8
    # r9 = n % 4   (tail element count)
    movq    %rdi, %r9
    andq    $3, %r9

    # carry vector (broadcast of running total) = 0
    vpxor   %xmm0, %xmm0, %xmm0

    testq   %r8, %r8
    jz      .Ltail_extract

.Lblock_loop:
    vmovdqu (%rsi), %ymm1              # y1 = [a0,a1,a2,a3]

    vpermq  $0x93, %ymm1, %ymm2        # y2 = [a3,a0,a1,a2]
    vpaddq  %ymm2, %ymm1, %ymm3        # y3 = y1 + y2 = [a0+a3, a0+a1, a1+a2, a2+a3]
    vpblendd $0x0E, %ymm3, %ymm1, %ymm3 # y3 = lane0<-y1 (a0), lanes1-3<-y3

    vpermq  $0x40, %ymm3, %ymm2        # y2 = [s1_0, s1_0, s1_0, s1_1] = [a0,a0,a0,a0+a1]
    vpaddq  %ymm2, %ymm3, %ymm4        # y4 = y3 + y2 = [junk, junk, a0+a1+a2, total]
    vpblendd $0x0C, %ymm4, %ymm3, %ymm4 # y4 = lanes0,1<-y3, lanes2,3<-y4
                                        #    = [a0, a0+a1, a0+a1+a2, total]

    vpaddq  %ymm0, %ymm4, %ymm4        # add carry (running total of previous blocks)
    vmovdqu %ymm4, (%rdx)

    vpermq  $0xFF, %ymm4, %ymm0        # y0 = broadcast of lane 3 = new running total

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %r8
    jnz     .Lblock_loop

.Ltail_extract:
    # scalar carry = qword 3 of the carry vector
    vextracti128 $1, %ymm0, %xmm1
    vmovq   %xmm1, %r10

    testq   %r9, %r9
    jz      .Ldone
.Ltail_loop:
    addq    (%rsi), %r10
    movq    %r10, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r9
    jnz     .Ltail_loop

.Ldone:
    ret

    .size prefix_sum, . - prefix_sum
