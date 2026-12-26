# prefix_sum(long n, const long *a, long *out)
# Computes out[i] = sum_{j=0..i} a[j] for 0 <= i < n.
#
# Strategy:
#   - Process 4 elements at a time with AVX2 (256-bit int64 lanes).
#     Each block: add running carry, compute in-block prefix, store,
#     extract new carry (block's last prefix value).
#   - Remaining 0..3 elements handled scalar with the same carry.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    # %rdi = n, %rsi = a, %rdx = out
    vpxor    %ymm0, %ymm0, %ymm0        # ymm0 = running carry (broadcast), starts at 0
    vpxor    %ymm3, %ymm3, %ymm3        # ymm3 = zero vector (for blending)
    xorl     %r8d, %r8d                 # r8  = element index i = 0
    leaq     -4(%rdi), %r10             # r10 = n - 4 (last inclusive full-block start)

.Lblk_loop:
    cmpq     %r10, %r8
    jg       .Ltail_prep                # i > n-4 -> no full block left

    vmovdqu  (%rsi,%r8,8), %ymm1        # ymm1 = [a[i], a[i+1], a[i+2], a[i+3]]
    vpaddq   %ymm0, %ymm1, %ymm1        # add carry from previous blocks

    # In-lane prefix: shift left by 8 bytes within each 128-bit lane and add.
    vpslldq  $8, %ymm1, %ymm2           # ymm2 = [0, a0, 0, a2]   (a_k including carry)
    vpaddq   %ymm2, %ymm1, %ymm1        # ymm1 = [a0, a0+a1, a2, a2+a3]

    # Cross-lane fix-up: add elem1 to elements 2 and 3 only.
    vpermq   $0x55, %ymm1, %ymm2        # ymm2 = broadcast(a0+a1) to all elements
    vpblendd $0xf0, %ymm2, %ymm3, %ymm2 # keep elem1 on dwords 4..7, zero elsewhere
    vpaddq   %ymm2, %ymm1, %ymm1        # ymm1 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    vmovdqu  %ymm1, (%rdx,%r8,8)        # store block result
    vpermq   $0xff, %ymm1, %ymm0        # carry = broadcast(elem3) for next block

    addq     $4, %r8
    cmpq     %r10, %r8
    jle      .Lblk_loop

.Ltail_prep:
    vpextrq  $0, %xmm0, %r11            # scalar carry (all lanes equal)
.Ltail_loop:
    cmpq     %rdi, %r8
    jae      .Ldone
    movq     (%rsi,%r8,8), %rax
    addq     %rax, %r11
    movq     %r11, (%rdx,%r8,8)
    addq     $1, %r8
    jmp      .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum
