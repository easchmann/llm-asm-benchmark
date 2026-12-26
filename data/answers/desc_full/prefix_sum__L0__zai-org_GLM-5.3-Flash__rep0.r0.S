# void prefix_sum(long n, const long *a, long *out)
# Computes running (inclusive) prefix sums of a[] into out[].
#
# System V AMD64 ABI: n = rdi, a = rsi, out = rdx (rdi/rsi/rdx/... caller-saved).
# Vectorized with AVX2 over 4-qword vectors, scalar tail, scalar carry.
# Algorithm per vector [x0 x1 x2 x3] with incoming carry c (broadcast):
#   step 1: t = x + shiftright1_masked(x)   -> [x0, x0+x1, x1+x2, x2+x3]
#   step 2: t = t + shiftright2_masked(t)   -> full intra-vector prefix
#   step 3: out = t + c ; new carry = lane 3 of result.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    vpxor   %xmm5, %xmm5, %xmm5        # ymm5 = zero (for blending lane masks)
    vpxor   %xmm0, %xmm0, %xmm0        # xmm0 low qword = carry (starts at 0)

    mov    %rdi, %rax
    and    $-4, %rax                   # number of elements handled vectorized
    xor    %rcx, %rcx                  # element index i

.Lvec_loop:
    cmp    %rax, %rcx
    jae    .Ltail

    vmovdqu (%rsi,%rcx,8), %ymm1       # x = [x0 x1 x2 x3]

    # step 1: shift vector right by one qword, zero lane 0, add
    vpermq  $0x90, %ymm1, %ymm2        # [x0 x0 x1 x2]
    vpblendd $0x03, %ymm5, %ymm2, %ymm2  # [0 x0 x1 x2]
    vpaddq  %ymm2, %ymm1, %ymm1        # [x0, x0+x1, x1+x2, x2+x3]

    # step 2: shift by two qwords, zero lanes 0,1
    vpermq  $0x40, %ymm1, %ymm2        # [y0 y0 y0 y1]
    vpblendd $0x0F, %ymm5, %ymm2, %ymm2 # [0, 0, y0, y1]
    vpaddq  %ymm2, %ymm1, %ymm1        # full intra-vector prefix

    # add carry-in
    vpbroadcastq %xmm0, %ymm3
    vpaddq  %ymm3, %ymm1, %ymm1        # t + c

    vmovdqu %ymm1, (%rdx,%rcx,8)

    # new carry = lane 3 of result
    vextracti128 $1, %ymm1, %xmm1
    vpextrq $1, %xmm1, %r10
    movq    %r10, %xmm0

    add    $4, %rcx
    jmp    .Lvec_loop

.Ltail:
    movq   %xmm0, %r10                 # carry into scalar loop
.Ltail_loop:
    cmp    %rdi, %rcx
    jae    .Ldone
    mov    (%rsi,%rcx,8), %r11
    add    %r11, %r10                  # s += a[i]
    mov    %r10, (%rdx,%rcx,8)         # out[i] = s
    inc    %rcx
    jmp    .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, . - prefix_sum
