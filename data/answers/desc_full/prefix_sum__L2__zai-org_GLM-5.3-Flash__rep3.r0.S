# prefix_sum(long n, const long *a, long *out)
# Computes the inclusive prefix sum of `a` into `out`.
#
# System V AMD64 ABI, GNU assembler, AT&T syntax.
# Uses AVX2: processes 4 int64 lanes per iteration with an in-register
# Hillis-Steele scan (two blend-shift-add steps), carrying the running
# total across blocks, then finishes any remainder (n & 3) scalars.
#
# Register usage (System V):
#   rdi = n   rsi = a   rdx = out
#   rcx = full 4-lane block count
#   r9  = tail element count (n & 3)
#   rsi/rdx advanced by 32 bytes per vector block, 8 bytes per scalar
#   r11 = scalar running carry for the tail
#   ymm3 = broadcast vector carry across vector blocks

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    # rcx = n / 4  (number of full 4-element blocks)
    mov     %rdi, %rcx
    shr     $2, %rcx
    # r9 = n % 4  (tail elements, 0..3; n >= 1)
    mov     %rdi, %r9
    and     $3, %r9

    # vector carry = 0
    vpxor   %ymm3, %ymm3, %ymm3

    test    %rcx, %rcx
    jz      .Ltail_start

    /*
     * Vector main loop: 4 int64s per iteration.
     * Per block, starting from v = [a0, a1, a2, a3] and carry c:
     *   s = scan1(v)  with lane0 = a0 + c        (step distance 1)
     *   t = scan2(s)  = s + perm2(s)             (step distance 2)
     *   out block = [s0, s1, t2, t3]
     *   new carry = t3 (== whole-block total including c)
     */
.Lvec_loop:
    vmovdqu (%rsi), %ymm0                    # ymm0 = [a0, a1, a2, a3]

    # ---- scan step 1 (distance 1), carry folded into lane 0 ----
    vpermq  $0x90, %ymm0, %ymm1              # ymm1 = [a0, a0, a1, a2]
    vpaddq  %ymm0, %ymm1, %ymm1              # ymm1 = [2a0, a0+a1, a1+a2, a2+a3]
    vpaddq  %ymm3, %ymm0, %ymm2              # ymm2 = [a0+c, a1+c, a2+c, a3+c]
    vpblendd $0x03, %ymm1, %ymm2, %ymm1      # ymm1 = s = [a0+c, a0+a1, a1+a2, a2+a3]

    # ---- scan step 2 (distance 2) ----
    vpermq  $0x40, %ymm1, %ymm2              # ymm2 = [s0, s0, s0, s1]
    vpaddq  %ymm1, %ymm2, %ymm2              # ymm2 = [2s0, s0+s1, s0+s2, s1+s3]

    # ---- final block: lanes 0,1 from s, lanes 2,3 from step-2 result ----
    vpblendd $0x0f, %ymm2, %ymm1, %ymm2      # out = [s0, s1, s0+s2, s1+s3]

    vmovdqu %ymm2, (%rdx)

    # new carry = last element, broadcast for next block
    vpermq  $0xff, %ymm2, %ymm3

    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvec_loop

.Ltail_start:
    # Scalar carry = low 64 bits of vector carry.
    vmovq   %xmm3, %r11

    # Scalar tail: r9 elements, r9 may be 0.
    test    %r9, %r9
    jz      .Ldone

.Ltail_loop:
    mov     (%rsi), %rax
    add     %rax, %r11
    mov     %r11, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %r9
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, .-prefix_sum
