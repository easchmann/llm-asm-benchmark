# prefix_sum(long n, const long *a, long *out)
# Computes inclusive prefix sums: out[i] = a[0] + ... + a[i].
#
# System V AMD64 calling convention:
#   rdi = n, rsi = a, rdx = out
#
# Strategy:
#   - out[0] = a[0], keep a scalar running total 'run' (rax) of all elements
#     processed so far.
#   - Main loop processes blocks of 4 elements with AVX2:
#       x      = a[i..i+3]
#       s1     = x + [0, x0, x1, x2]            (first shifted add)
#       s2     = s1 + [0, 0, s1_0, s1_1]        (second shifted add)
#       out    = s2 + broadcast(run)            (in-block prefix + carry-in)
#     The "[0, ...]" shifts are built with vpermq + vpblendd against a zero
#     vector so lane 0 stays correct.
#     Block total (last lane) is folded back into 'run'.
#   - Remaining 1..3 elements are done with a scalar loop.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    # ---- handle element 0 scalarly, initialize running sum ----
    movq    (%rsi), %rax            # run = a[0]
    movq    %rax, (%rdx)            # out[0] = a[0]

    leaq    -1(%rdi), %rcx          # elements left to process
    addq    $8, %rsi                # advance a
    addq    $8, %rdx                # advance out

    cmpq    $4, %rcx
    jb      .Ltail                  # fewer than 4 remaining -> scalar tail

    vpxor   %ymm3, %ymm3, %ymm3     # ymm3 = 0 (for the blends)

.Lloop:
    vmovdqu (%rsi), %ymm0           # x = [a_i, a_i+1, a_i+2, a_i+3]

    # s1 = x + [0, x0, x1, x2]
    vpermq  $0x90, %ymm0, %ymm1     # [x0, x0, x1, x2] (lane0 garbage)
    vpblendd $0x0C, %ymm3, %ymm1, %ymm1   # [0, x0, x1, x2]
    vpaddq  %ymm1, %ymm0, %ymm0     # s1 = [x0, x0+x1, x1+x2, x2+x3]

    # s2 = s1 + [0, 0, s1_0, s1_1]
    vpermq  $0x40, %ymm0, %ymm1     # [s1_0, s1_0, s1_1, s1_1]
    vpblendd $0x0C, %ymm3, %ymm1, %ymm1   # [0, 0, s1_0, s1_1]
    vpaddq  %ymm1, %ymm0, %ymm0     # s2 = in-block inclusive prefix

    # add the carry-in from all previous blocks
    vmovq   %rax, %xmm2
    vpbroadcastq %xmm2, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0     # out block = prefix + run

    vmovdqu %ymm0, (%rdx)

    # run += (a_i + a_i+1 + a_i+2 + a_i+3) = lane 3 of result
    vextracti128 $1, %ymm0, %xmm1
    vmovq   %xmm1, %r8
    addq    %r8, %rax

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lloop

.Ltail:
    testq   %rcx, %rcx
    jz      .Ldone
.Ltail_loop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
