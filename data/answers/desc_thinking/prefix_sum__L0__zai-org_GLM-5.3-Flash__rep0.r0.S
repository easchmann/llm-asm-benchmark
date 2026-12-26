#
# void prefix_sum(long n, const long *a, long *out)
#
# Computes out[i] = a[0] + ... + a[i] for i in [0, n).
#
# Strategy:
#   - If n >= 16, process full 4-element (256-bit) blocks with AVX2,
#     carrying the last partial sum across blocks in ymm0.
#   - The remainder (and any n < 16) is handled with a scalar loop.
#
# System V AMD64 args: rdi = n, rsi = a, rdx = out
#

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    xorl  %ecx, %ecx                  # rcx = element/block index = 0
    xorl  %eax, %eax                  # rax = scalar running sum = 0
    cmpq  $16, %rdi
    jb    .Lscalar                    # small n: go straight to scalar loop

    movq  %rdi, %r9
    shrq  $2, %r9                     # r9 = number of full 4-element blocks
    vpxor %xmm0, %xmm0, %xmm0         # carry (broadcast qword) = 0

.Lvloop:
    vmovdqu (%rsi), %ymm1             # load 4 elements (may be unaligned)
    vpaddq %ymm0, %ymm1, %ymm1        # add carry-in and accumulate partial sums
    vmovdqu %ymm1, (%rdx)             # store 4 outputs
    vextracti128 $1, %ymm1, %xmm1     # get high 128-bit lane (qwords 2,3)
    vpextrq $3, %xmm1, %rax           # rax = a[0..i] total after this block
    vmovq  %rax, %xmm0                # put carry into xmm0 lane 0
    vpbroadcastq %xmm0, %ymm0         # broadcast carry to all lanes
    addq  $32, %rsi                   # advance a by 4 longs
    addq  $32, %rdx                   # advance out by 4 longs
    incq  %rcx                        # next 4-element block
    cmpq  %r9, %rcx
    jb    .Lvloop

    vzeroupper                        # clear upper ymm bits for SSE caller

    shlq  $2, %rcx                    # rcx = index of first unprocessed element

.Lscalar:
    cmpq  %rdi, %rcx
    jae   .Ldone                      # no tail
.Lsloop:
    addq  (%rsi,%rcx,8), %rax         # s += a[i]
    movq  %rax, (%rdx,%rcx,8)         # out[i] = s
    incq  %rcx
    cmpq  %rdi, %rcx
    jb    .Lsloop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
