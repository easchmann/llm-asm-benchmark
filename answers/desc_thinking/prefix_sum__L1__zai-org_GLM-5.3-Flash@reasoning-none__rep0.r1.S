# void prefix_sum(long n, const long *a, long *out)
#
# out[i] = a[0] + a[1] + ... + a[i]        (inclusive running sums)
#
# System V AMD64 ABI, GNU as, AT&T syntax.
#   rdi = n (>= 1), rsi = a, rdx = out (a and out do not overlap)
#
# Strategy: 4 elements per iteration. The block is prefix-scanned in
# registers with two vpaddq steps (Hillis-Steele), then the running
# total carried in from all previous blocks (broadcast in both lanes
# of xmm3) is added, and the block is stored. The last element of a
# block is the new running total, refreshed via vpunpckhqdq broadcast.
# Key point: to give lane i the value of lane i-1, the shift must move
# bytes toward HIGHER addresses, i.e. vpslldq (zeroing the low lanes),
# NOT vpsrldq (which brings the high lanes down into the low lanes).

    .text
    .p2align 4
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    # carry vector: both lanes = running sum of all elements done so far
    vpxor            %xmm3, %xmm3, %xmm3

.Lblock:
    cmp             $4, %rdi
    jl              .Ltail

    # load a[i..i+3]: lanes low -> high  [ a0 | a1 | a2 | a3 ]
    vmovdqu         (%rsi), %xmm0

    # scan step 1: add the element one lane down
    #   vpslldq $8:  [ a0 | a1 | a2 | a3 ] -> [  0 | a0 | a1 | a2 ]
    vpslldq         $8, %xmm0, %xmm1
    vpaddq          %xmm1, %xmm0, %xmm0
    # now: [ a0 | a0+a1 | a1+a2 | a2+a3 ]

    # scan step 2: add the element two lanes down
    #   vpslldq $16: -> [ 0 | 0 | a0 | a0+a1 ]
    vpslldq         $16, %xmm0, %xmm1
    vpaddq          %xmm1, %xmm0, %xmm0
    # now: [ a0 | a0+a1 | a0+a1+a2 | a0+a1+a2+a3 ]

    # add the running total carried in from the previous blocks
    vpaddq          %xmm3, %xmm0, %xmm0

    vmovdqu         %xmm0, (%rdx)

    # new running sum = out[i+3]; broadcast to both lanes of the carry
    vpunpckhqdq     %xmm0, %xmm0, %xmm3

    add             $32, %rsi
    add             $32, %rdx
    sub             $4, %rdi
    jmp             .Lblock

.Ltail:
    vmovq           %xmm3, %r9              # scalar running sum
.Ltail_loop:
    test            %rdi, %rdi
    jz              .Ldone
    mov             (%rsi), %rax
    add             %rax, %r9
    mov             %r9, (%rdx)
    add             $8, %rsi
    add             $8, %rdx
    dec             %rdi
    jnz             .Ltail_loop
.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
