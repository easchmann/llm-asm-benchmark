    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n (>= 1)
#   rsi = a
#   rdx = out
#
# AVX2: 4 int64 lanes per iteration. Per block:
#   1. Inclusive prefix within the 4-lane block via two
#      "permute (shift lanes) + mask (zero fill) + vpaddq" rounds.
#   2. Add broadcast running carry to all lanes, store, then
#      broadcast lane 3 as the new carry.
# Remaining n mod 4 elements are handled by a scalar tail loop.
#
# Clobbers only caller-saved registers (rax, r8-r10, ymm0-4); no stack use.

prefix_sum:
    # r9 = vec_end = n rounded down to a multiple of 4
    movq    %rdi, %r9
    andq    $-4, %r9

    # ymm4 = carry = 0; load constant lane masks
    vpxor   %ymm4, %ymm4, %ymm4
    vmovdqa .Lmask1(%rip), %ymm2      # [0,-1,-1,-1]
    vmovdqa .Lmask2(%rip), %ymm3      # [0,0,-1,-1]

    xorl    %r8d, %r8d                # i = 0
    cmpq    %r9, %r8
    jae     .Ltail_init               # skip main loop if n < 4

    .p2align 4
.Lvec_loop:
    vmovdqu (%rsi,%r8,8), %ymm0       # x = a[i..i+3]

    vpermq  $0x90, %ymm0, %ymm1       # [x0,x0,x1,x2]
    vpand   %ymm2, %ymm1, %ymm1       # [0, x0,x1,x2]
    vpaddq  %ymm1, %ymm0, %ymm0       # [x0, x0+x1, x1+x2, x2+x3]

    vpermq  $0x40, %ymm0, %ymm1       # [y0,y0,y0,y1]
    vpand   %ymm3, %ymm1, %ymm1       # [0, 0, y0, y1]
    vpaddq  %ymm1, %ymm0, %ymm0       # inclusive prefix within block

    vpaddq  %ymm4, %ymm0, %ymm0       # add running carry
    vmovdqu %ymm0, (%rdx,%r8,8)       # out[i..i+3]
    vpermq  $0xFF, %ymm0, %ymm4       # carry = broadcast(lane 3)

    addq    $4, %r8
    cmpq    %r9, %r8
    jb      .Lvec_loop

.Ltail_init:
    # rax = sum of elements processed so far
    xorl    %eax, %eax
    testq   %r8, %r8
    je      .Ltail_check              # n < 4: total is 0
    movq    -8(%rdx,%r8,8), %rax      # reload out[vec_end-1] (just stored)
.Ltail_check:
    cmpq    %rdi, %r8
    jae     .Ldone                    # n was a multiple of 4

.Ltail_loop:
    movq    (%rsi,%r8,8), %r10
    addq    %r10, %rax
    movq    %rax, (%rdx,%r8,8)
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   prefix_sum, .-prefix_sum

    .section .rodata
    .p2align 5
.Lmask1:                              # zero-fill mask for 1-lane shift
    .quad 0, -1, -1, -1
.Lmask2:                              # zero-fill mask for 2-lane shift
    .quad 0, 0, -1, -1

    .section .note.GNU-stack,"",@progbits
