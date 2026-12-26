    .file   "prefix_sum.S"

#
# void prefix_sum(long n, const long *a, long *out);
#
# System V AMD64 ABI:
#       rdi = n          (number of elements, >= 1)
#       rsi = a          (input array,  n * 8 bytes)
#       rdx = out        (output array, n * 8 bytes)
#
# out[i] = a[0] + a[1] + ... + a[i]
#
# Strategy:
#   * AVX2 main loop, 8 elements per iteration (2 x 4 qwords).
#       - inclusive scan of each 4-qword vector with two cross-lane
#         permutes + adds (vpermq / vpaddq), zero-filled "shifts"
#         done with vpblendd.
#       - the horizontal sum of the first 4-lane block is added to the
#         second block, and the running total (kept as a broadcast
#         vector) is added to both blocks before the store.
#       - the new running total is obtained by duplicating the last
#         element (vpermq $0xFF), so the loop-carried dependency chain is
#         only 1 vpaddq + 1 vpermq per 8 elements.
#   * scalar loop for the remaining 0..7 elements.
#

    .text
    .p2align 5

    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone                  # n <= 0: nothing to do

    xorq    %r10, %r10              # scalar carry = 0
    cmpq    $8, %rdi
    jb      .Lscalar                # short input: scalar loop only

    # ---------------------------------------------------------------
    # ymm8 = 0          : used to zero-fill the not-yet-written lanes
    # ymm9 = [t,t,t,t]  : running total, broadcast
    # ---------------------------------------------------------------
    vpxor   %ymm8, %ymm8, %ymm8
    vpxor   %ymm9, %ymm9, %ymm9

    .p2align 5
.Lloop8:
    vmovdqu (%rsi),     %ymm0       # v0 = a[i .. i+3]
    vmovdqu 32(%rsi),   %ymm1       # v1 = a[i+4 .. i+7]

    # ---- inclusive scan of v0 -> ymm2 -------------------------------
    vpermq  $0x93, %ymm0, %ymm3     # [3,0,1,2]
    vpblendd $0x03, %ymm8, %ymm3, %ymm3   # [0,0,1,2]  (low qword = 0)
    vpaddq  %ymm3, %ymm0, %ymm2     # [x0, x0+x1, x1+x2, x2+x3]
    vpermq  $0x4F, %ymm2, %ymm3     # [3,3,0,1]
    vpblendd $0x0F, %ymm8, %ymm3, %ymm3   # [0,0,s0,s1] (low 128 bits = 0)
    vpaddq  %ymm3, %ymm2, %ymm2     # ymm2 = [a[i], a[i]+a[i+1], ...]

    # ---- inclusive scan of v1 -> ymm4 -------------------------------
    vpermq  $0x93, %ymm1, %ymm5
    vpblendd $0x03, %ymm8, %ymm5, %ymm5
    vpaddq  %ymm5, %ymm1, %ymm4
    vpermq  $0x4F, %ymm4, %ymm5
    vpblendd $0x0F, %ymm8, %ymm5, %ymm5
    vpaddq  %ymm5, %ymm4, %ymm4

    # ---- carry sum of the first block into the second block ---------
    vpermq  $0xFF, %ymm2, %ymm5     # [c,c,c,c], c = sum of a[i..i+3]
    vpaddq  %ymm5, %ymm4, %ymm4

    # ---- add the running total -------------------------------------
    vpaddq  %ymm9, %ymm2, %ymm2
    vpaddq  %ymm9, %ymm4, %ymm4

    vmovdqu %ymm2, (%rdx)
    vmovdqu %ymm4, 32(%rdx)

    # ---- new running total = last element written ------------------
    vpermq  $0xFF, %ymm4, %ymm9

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $8, %rdi
    cmpq    $8, %rdi
    jae     .Lloop8

    # rdi = number of trailing elements (0..7)
    testq   %rdi, %rdi
    jz      .Ldone
    movq    -8(%rdx), %r10          # carry = last prefix stored

    .p2align 4
.Lscalar:
    movq    (%rsi), %rax
    addq    %r10, %rax
    movq    %rax, (%rdx)
    movq    %rax, %r10
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
