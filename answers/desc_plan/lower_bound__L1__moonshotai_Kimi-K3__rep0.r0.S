    .text
    .globl  lower_bound
    .type   lower_bound, @function

# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Per query: branchless binary search whose trip count
# (ceil(log2(n)) halvings + 1 final test) depends only on n.
# Four independent queries run in lockstep in AVX2 lanes;
# lanes differ only by a masked add of "half".
#
# ymm0 = pos (4 lanes)      ymm1 = keys (4 lanes)
# ymm2 = gathered values    ymm3 = gather indices
# ymm4 = gather mask (rebuilt before every gather)
# ymm5 = condition mask     ymm6 = broadcast half
# ymm14 = four qwords of 1
#
# r9  = t (query index)     r10 = half[PAD] (bulk) / pos (tail)
# r11 = len                 r12 = q & -4 (bulk) / half (tail)
# rbx = key (tail)          rax = scratch

lower_bound:
    pushq   %rbx
    pushq   %r12

    # ymm14 = constant four qwords of 1
    vpcmpeqd %ymm14, %ymm14, %ymm14
    vpsrlq  $63, %ymm14, %ymm14

    movq    %rdx, %r12              # bulk end = q & -4
    andq    $-4, %r12
    xorl    %r9d, %r9d              # t = 0

    testq   %r12, %r12
    jle     .Ltail_head             # q < 4: no bulk work

    .p2align 4
.Lbulk:
    vmovdqu (%rcx,%r9,8), %ymm1     # load 4 keys
    vpxor   %ymm0, %ymm0, %ymm0     # pos = 0 in all lanes
    movq    %rdi, %r11              # len = n
    cmpq    $1, %r11
    jle     .Lfinal                 # n == 1: skip halving loop

    .p2align 4
.Linner:                            # while (len > 1)
    movq    %r11, %r10
    shrq    $1, %r10                # half = len >> 1
    vmovq   %r10, %xmm6
    vpbroadcastq %xmm6, %ymm6       # broadcast half
    vpaddq  %ymm6, %ymm0, %ymm3     # pos + half
    vpsubq  %ymm14, %ymm3, %ymm3    # j = pos + half - 1
    vpcmpeqd %ymm4, %ymm4, %ymm4    # all-ones gather mask
    vpgatherqq %ymm4, (%rsi,%ymm3,8), %ymm2   # sorted[j]
    vpcmpgtq %ymm2, %ymm1, %ymm5    # sorted[j] < key (signed)
    vpand   %ymm6, %ymm5, %ymm5     # half where true, else 0
    vpaddq  %ymm5, %ymm0, %ymm0     # pos += (sorted[j] < key) ? half : 0
    subq    %r10, %r11              # len -= half
    cmpq    $1, %r11
    jg      .Linner

.Lfinal:                            # final test on sorted[pos]
    vpcmpeqd %ymm4, %ymm4, %ymm4
    vpgatherqq %ymm4, (%rsi,%ymm0,8), %ymm2   # sorted[pos]
    vpcmpgtq %ymm2, %ymm1, %ymm5    # sorted[pos] < key
    vpand   %ymm14, %ymm5, %ymm5    # 1 where true, else 0
    vpaddq  %ymm5, %ymm0, %ymm0     # pos += carry
    vmovdqu %ymm0, (%r8,%r9,8)      # idx[t..t+3]
    addq    $4, %r9
    cmpq    %r12, %r9
    jl      .Lbulk

.Ltail_head:
    cmpq    %rdx, %r9
    jge     .Ldone                  # q % 4 == 0: nothing left

    .p2align 4
.Ltail:                             # scalar remainder loop
    movq    (%rcx,%r9,8), %rbx      # key
    xorl    %r10d, %r10d            # pos = 0
    movq    %rdi, %r11              # len = n
    cmpq    $1, %r11
    jle     .Ltail_final

.Ltail_inner:                       # while (len > 1)
    movq    %r11, %r12
    shrq    $1, %r12                # half = len >> 1
    leaq    -1(%r10,%r12), %rax     # j = pos + half - 1
    movq    (%rsi,%rax,8), %rax     # sorted[j]
    cmpq    %rbx, %rax              # sorted[j] < key ?
    leaq    (%r10,%r12), %rax       # pos + half (LEA keeps flags)
    cmovl   %rax, %r10              # move right if strictly less
    subq    %r12, %r11              # len -= half
    cmpq    $1, %r11
    jg      .Ltail_inner

.Ltail_final:                       # final test on sorted[pos]
    movq    (%rsi,%r10,8), %rax
    cmpq    %rbx, %rax
    setl    %al                     # sorted[pos] < key
    movzbl  %al, %eax
    addq    %rax, %r10
    movq    %r10, (%r8,%r9,8)       # idx[t]
    addq    $1, %r9
    cmpq    %rdx, %r9
    jl      .Ltail

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
