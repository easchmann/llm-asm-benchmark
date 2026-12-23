# prefix_sum(long n, const long *a, long *out)
# GNU assembler, AT&T syntax, x86-64 Linux System V.
#
# rdi = n (>= 1), rsi = a, rdx = out
#
# Register map:
#   rdi : remaining element count (vector loop: -=4, tail: -=1)
#   rsi : read pointer  into a     (+32 / +8 per iteration)
#   rdx : write pointer into out   (+32 / +8 per iteration)
#   rax : scratch for scalar tail
#   r8  : scalar running total (carry) for the tail
#   ymm0: loaded block -> in-block scan -> global scan
#   ymm1: narrow temp used once to extract the carry
#   ymm2: broadcast carry = sum of all elements before current block
#   ymm3: constant zero vector
#
# No callee-saved registers used; leaf function; no stack traffic.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    # zero the carry vector
    vpxor   %ymm3, %ymm3, %ymm3
    vmovaps %ymm3, %ymm2

.Lvec_loop:
    cmp     $4, %rdi
    jb      .Lextract
    vmovdqu (%rsi), %ymm0          # [x0 x1 x2 x3]

    # step 1: add shifted-by-one block
    vpermq  $0x90, %ymm0, %ymm1    # [x0 x0 x1 x2]
    vpblendd $0x03, %ymm3, %ymm1, %ymm1   # [0 x0 x1 x2]
    vpaddq  %ymm1, %ymm0, %ymm0    # [x0 x0+x1 x1+x2 x2+x3]

    # step 2: add shifted-by-two block
    vpermq  $0x40, %ymm0, %ymm1    # [.. .. x0 x0+x1] (low lanes blended away)
    vpblendd $0x0F, %ymm3, %ymm1, %ymm1   # [0 0 x0 x0+x1]
    vpaddq  %ymm1, %ymm0, %ymm0    # [x0 x0+x1 x0+x1+x2 x0+x1+x2+x3]

    # add carry from all previous blocks
    vpaddq  %ymm2, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)

    # new carry: broadcast last lane
    vpermq  $0xFF, %ymm0, %ymm2

    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    jmp     .Lvec_loop

.Lextract:
    # scalar running total r8 = carry (0 if no vector loop ran)
    vextracti128 $0x00, %ymm2, %xmm1
    vmovq   %xmm1, %r8

.Ltail:
    test    %rdi, %rdi
    je      .Ldone
    mov     (%rsi), %rax
    add     %rax, %r8
    mov     %r8, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    sub     $1, %rdi
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, . - prefix_sum
