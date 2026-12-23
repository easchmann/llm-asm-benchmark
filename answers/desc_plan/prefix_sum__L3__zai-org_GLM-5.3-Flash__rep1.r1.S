# prefix_sum(long n, const long *a, long *out)
# GNU assembler, AT&T syntax, x86-64 System V (Linux)
# Uses SSE2/AVX/AVX2 only (no AVX-512). No calls.
#
# out[i] = a[0] + a[1] + ... + a[i], computed in blocks of 4 with AVX2,
# plus a scalar tail for n % 4 leftover elements.
#
# Fix vs. previous attempt: the scratch register holding the per-half
# broadcast is separate (xmm5) from the low-half prefix (xmm2), so the
# recombinaton step still sees the real [a0, s01] prefix and not a
# broadcast that warped lanes 0..1.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    push    %rbx                        # callee-saved: holds the running carry
    xor     %ebx, %ebx                  # carry = 0 (sum of elements before pos 0)
    vpxor   %xmm0, %xmm0, %xmm0         # ymm0 = permanent zero vector

    # rcx = number of full 4-element blocks = n >> 2  ( == (n & ~3) >> 2 )
    mov     %rdi, %rcx
    shr     $2, %rcx
    # r8d = tail element count = n & 3   (0..3)
    mov     %edi, %r8d
    and     $3, %r8d

    test    %rcx, %rcx
    jz      .Ltail                      # n < 4: skip vector loop entirely

.Lvec_loop:
    # ymm1 = [a_i, a_i+1, a_i+2, a_i+3]
    vmovdqu (%rsi), %ymm1

    # split into 128-bit halves
    vextracti128 $0, %ymm1, %xmm2       # xmm2 = [a_i,   a_i+1]
    vextracti128 $1, %ymm1, %xmm3       # xmm3 = [a_i+2, a_i+3]

    # per-half 2-lane prefix via zero-fill shuffle: [0, x0] then add
    vpunpcklqdq %xmm2, %xmm0, %xmm4     # xmm4 = [0, a_i]
    vpaddq      %xmm4, %xmm2, %xmm2     # xmm2 = [a_i, s01]      (lo_p, kept intact)
    vpunpcklqdq %xmm3, %xmm0, %xmm4     # xmm4 = [0, a_i+2]
    vpaddq      %xmm4, %xmm3, %xmm3     # xmm3 = [a_i+2, s23]    (hi_p)

    # cross-half carry: broadcast lo_p[1] = s01 into a SCRATCH register
    # (must not clobber xmm2, which is still needed for recombination)
    vpbroadcastq %xmm2, %xmm5           # xmm5 = [s01, s01]
    vpaddq      %xmm5, %xmm3, %xmm3     # xmm3 = [s01+a_i+2, s01+s23] (hi_f)

    # rebuild the local inclusive prefix vector (lane 3 = block total)
    vinserti128 $0, %xmm2, %ymm0, %ymm1 # ymm1 = [lo_p, 0, 0]
    vinserti128 $1, %xmm3, %ymm1, %ymm1 # ymm1 = [lo_p, hi_f]

    # add the running carry (broadcast) and store
    vmovq       %rbx, %xmm4
    vpbroadcastq %xmm4, %ymm4
    vpaddq      %ymm4, %ymm1, %ymm1     # true prefix for this block
    vmovdqu     %ymm1, (%rdx)

    # carry update: extract local block total (lane 3 of hi_f) and add
    vpbroadcastq %xmm3, %xmm5           # both lanes = block total
    vmovq       %xmm5, %rax
    add         %rax, %rbx

    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvec_loop

.Ltail:
    test    %r8d, %r8d
    jz      .Ldone

.Ltail_loop:
    mov     (%rsi), %rax
    add     %rax, %rbx                  # running sum up to and including this element
    mov     %rbx, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8d
    jnz     .Ltail_loop

.Ldone:
    pop     %rbx
    ret

    .size   prefix_sum, . - prefix_sum
