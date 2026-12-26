# void prefix_sum(long n, const long *a, long *out)
# System V AMD64: rdi = n, rsi = a, rdx = out
#
# Computes out[i] = a[0] + a[1] + ... + a[i].
#
# Strategy: process 4 elements at a time with AVX2.
# Within a 4-lane block the relative prefix sums are computed with two
# "shift right by k lanes + add" steps (permute + vpaddq), then the
# running total from previous blocks is broadcast and added.
# Any remaining 1..3 elements are handled with a scalar loop.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .align  16

prefix_sum:
    xorl    %eax, %eax                  # s = 0 (running sum)
    xorl    %ecx, %ecx                  # i = 0 (element index)

.Lvector_loop:
    leaq    4(%rcx), %r9                # i + 4
    cmpq    %rdi, %r9
    ja      .Ltail                      # fewer than 4 elements left

    # ---- load block of 4 int64: v = [v0, v1, v2, v3]
    vmovdqu (%rsi,%rcx,8), %ymm0

    # ---- step 1: t1 = v + (v shifted right by one lane)
    vpermq  $0x93, %ymm0, %ymm1         # [v3, v0, v1, v2]
    vpaddq  %ymm0, %ymm1, %ymm1         # [x,    v0+v1, v1+v2, v2+v3]

    # ---- step 2: t2 = t1 + (t1 shifted right by two lanes)
    vpermq  $0x4E, %ymm1, %ymm2         # [t1[2], t1[3], t1[0], t1[1]]
    vpaddq  %ymm1, %ymm2, %ymm2         # [x, x, v0+v1+v2, v0+v1+v2+v3]

    # ---- repair lanes: lane0 must be v0, lane1 must be v0+v1
    vpblendd $0x01, %ymm0, %ymm1, %ymm1 # [v0, v0+v1, v1+v2, v2+v3]
    vpblendd $0x0C, %ymm1, %ymm2, %ymm2 # [v0, v0+v1, v0+v1+v2, full] (relative)

    # ---- block sum (lane 3) for the running carry
    vpextrq $1, %xmm2, %r10

    # ---- absolute prefixes: add running sum s to every lane
    vmovq   %rax, %xmm3
    vpbroadcastq %xmm3, %ymm3
    vpaddq  %ymm3, %ymm2, %ymm2

    vmovdqu %ymm2, (%rdx,%rcx,8)
    addq    %r10, %rax                  # s += block sum
    addq    $4, %rcx
    jmp     .Lvector_loop

.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ldone
    addq    (%rsi,%rcx,8), %rax         # s += a[i]
    movq    %rax, (%rdx,%rcx,8)         # out[i] = s
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
