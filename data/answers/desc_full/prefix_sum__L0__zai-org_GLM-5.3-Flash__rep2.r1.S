# void prefix_sum(long n, const long *a, long *out)
#
# System V AMD64 calling convention:
#   n   -> %rdi  (number of elements, n >= 1)
#   a   -> %rsi  (input array,  n qwords)
#   out -> %rdx  (output array, n qwords, does not overlap a)
#
# Computes out[i] = a[0] + a[1] + ... + a[i]  (inclusive prefix sum).
#
# Strategy: AVX2 vector loop processes 4 qwords per iteration using a
# Hillis-Steele style in-register inclusive scan, plus a broadcast carry
# vector holding the running scalar sum; a scalar loop handles the tail
# (n % 4 elements).

    .text
    .globl prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    movq    %rdi, %r8                       # r8 = n
    andq    $-4, %r8                        # r8 = number of elements covered by full 4-blocks
    xorl    %eax, %eax                      # i = 0
    xorl    %r9d, %r9d                      # s = 0 (scalar running sum / carry)
    vpxor   %xmm4, %xmm4, %xmm4             # ymm4: zero vector for blends

    # ---- vector loop: 4 elements per iteration while (i + 4) <= n ----
.Lvec_loop:
    vmovq   %r9, %xmm3
    vpbroadcastq %xmm3, %ymm3               # ymm3 = [s,s,s,s] carry (prefix up to i-1)

    cmpq    %r8, %rax
    jge     .Ltail                          # fewer than 4 elements left

    vmovdqu (%rsi,%rax,8), %ymm0            # x = a[i .. i+3]  = [x0,x1,x2,x3]

    # Build S1 = [0, x0, x1, x2] (shift x right by one qword with zero fill)
    vpbroadcastq %xmm0, %ymm1               # [x0,x0,x0,x0]
    vpermq  $0x91, %ymm0, %ymm2             # [x1,x0,x1,x2]
    vpblendd $0x01, %ymm4, %ymm1, %ymm1     # [0,x0,x0,x0]
    vpblendd $0x0C, %ymm2, %ymm1, %ymm1     # [0,x0,x1,x2]
    vpaddq  %ymm1, %ymm0, %ymm0             # y1 = [x0, x0+x1, x1+x2, x2+x3]

    # Build S2 = [0, 0, y1_0, y1_1] (shift y1 right by two qwords)
    vpermq  $0x55, %ymm0, %ymm1             # [y1_1, y1_1, y1_1, y1_1]
    vpbroadcastq %xmm0, %ymm2               # [y1_0, y1_0, y1_0, y1_0]
    vpblendd $0x03, %ymm4, %ymm1, %ymm1     # [0,0,y1_1,y1_1]
    vpblendd $0x04, %ymm2, %ymm1, %ymm1     # [0,0,y1_0,y1_1]
    vpaddq  %ymm1, %ymm0, %ymm0             # y2 = inclusive scan of the block:
                                            #   [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]

    # Add carry from previous blocks (running sum through i-1)
    vpaddq  %ymm3, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx,%rax,8)            # out[i .. i+3] = result

    # Update scalar running sum s = out[i+3] (prefix through i+3)
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $1, %xmm1, %r9

    addq    $4, %rax
    jmp     .Lvec_loop

    # ---- scalar loop for the remaining (n % 4) elements ----
.Ltail:
    vzeroupper
.Lscalar_loop:
    cmpq    %rdi, %rax
    jge     .Ldone
    addq    (%rsi,%rax,8), %r9              # s += a[i]
    movq    %r9, (%rdx,%rax,8)              # out[i] = s
    incq    %rax
    jmp     .Lscalar_loop
.Ldone:
    ret

    .size   prefix_sum, . - prefix_sum
